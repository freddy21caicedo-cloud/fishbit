import 'dart:math' as math;
import '../../../feeding_nutrition/domain/models/feeding_record.dart';
import '../../../ponds_batches/domain/models/fish_batch.dart';
import '../../../ponds_batches/domain/models/pond.dart';
import '../../../sales_harvest/domain/models/batch_sale.dart';
import '../../../water_quality/domain/models/water_parameter.dart';
import '../models/jornal_record.dart';
import '../models/pond_liquidation_report.dart';

/// Motor zootécnico y financiero puro para el Liquidador de Estanques y Lotes.
/// Calcula población probable (conciliando despachos reales de FishSales), mortalidad oculta,
/// mermas en canal, FCA real cruzado con calidad de agua, impacto justo de mano de obra y fortalezas.
class PondLiquidationEngine {
  const PondLiquidationEngine._();

  static PondLiquidationReport evaluate({
    required Pond pond,
    FishBatch? batch,
    required double biomasaRealVendidaKg,
    required double pesoPromedioFinalG,
    required double precioVentaKg,
    required double totalBiomasaGranjaKg,
    required double totalNominaFijaGranja,
    required List<JornalRecord> jornalesGranja,
    required double totalEnergiaGranja,
    required double totalDepreciacionCapexMes,
    double? depreciacionDiariaCapex,
    List<BatchSale> batchSales = const [],
    List<WaterParameter> waterParameters = const [],
    List<FeedingRecord> feedingRecords = const [],
    double fcaObjetivo = 1.25,
    double pesoMetaCosechaG = 500.0,
  }) {
    final safeBiomasaVendida = math.max(0.0, biomasaRealVendidaKg);
    final safePesoPromedioG = math.max(1.0, pesoPromedioFinalG);
    final safePrecioKg = math.max(0.0, precioVentaKg);
    final especie = (batch?.especie.isNotEmpty == true)
        ? batch!.especie
        : (pond.especieActual.isNotEmpty ? pond.especieActual : 'Tilapia Roja');
    final diasCultivo = batch != null ? math.max(1, batch.diasDeCultivo) : 120;

    // 0. Conciliación con despachos reales de FishSales (raleos parciales + cosecha total)
    final activeSales = batchSales.where((s) => !s.anulada).toList();
    double salesVivoKg = 0.0;
    double salesArregladoKg = 0.0;
    double salesMermaKg = 0.0;
    double salesIngresosCop = 0.0;
    double salesPorCobrarCop = 0.0;
    int salesPecesContados = 0;
    double vivoConPecesContadosKg = 0.0;

    for (final s in activeSales) {
      final vKg = s.effectivePesoVivoKg;
      salesVivoKg += vKg;
      salesArregladoKg += s.effectivePesoArregladoKg;
      salesMermaKg += s.mermaKg;
      salesIngresosCop += s.ingresoBruto;
      if (s.isPendienteCobro) {
        salesPorCobrarCop += s.ingresoBruto;
      }
      if (s.cantidadPeces > 0) {
        salesPecesContados += s.cantidadPeces;
        vivoConPecesContadosKg += vKg;
      }
    }

    // Determinar si los inputs actuales reflejan los despachos de FishSales (sin edición manual divergente)
    final bool matchesSalesBiomass =
        activeSales.isNotEmpty && (safeBiomasaVendida - salesVivoKg).abs() <= 1.0;

    final double pesoArregladoTotalKg = matchesSalesBiomass
        ? salesArregladoKg
        : safeBiomasaVendida;
    final double mermaTotalKg = matchesSalesBiomass ? salesMermaKg : 0.0;
    final double mermaTotalPct =
        safeBiomasaVendida > 0 ? (mermaTotalKg / safeBiomasaVendida) * 100.0 : 0.0;

    // 1. Población probable y mortalidad oculta
    final int estimatedByWeight =
        ((safeBiomasaVendida * 1000.0) / safePesoPromedioG).round();

    final bool usaConteoRealFishSales =
        matchesSalesBiomass && salesPecesContados > 0;
    final int poblacionProbable;
    if (usaConteoRealFishSales) {
      final sinContarKg = math.max(0.0, salesVivoKg - vivoConPecesContadosKg);
      final estimadosRestantes = sinContarKg > 0.5
          ? ((sinContarKg * 1000.0) / safePesoPromedioG).round()
          : 0;
      poblacionProbable = salesPecesContados + estimadosRestantes;
    } else {
      poblacionProbable = estimatedByWeight;
    }

    final int poblacionBase = batch != null
        ? math.max(1, batch.poblacionBaseNeta)
        : math.max(1, poblacionProbable);
    final int mortalidadReportada = batch?.mortalidadAcumuladaPeces ?? 0;
    final int poblacionEsperada =
        math.max(0, poblacionBase - mortalidadReportada);

    final int mortalidadOcultaPeces = batch != null
        ? math.max(0, poblacionEsperada - poblacionProbable)
        : 0;
    final int superavitPeces = batch != null
        ? math.max(0, poblacionProbable - poblacionEsperada)
        : 0;

    final double mortalidadOcultaPct = poblacionBase > 0
        ? ((mortalidadOcultaPeces / poblacionBase) * 100.0).clamp(0.0, 100.0)
        : 0.0;
    final double supervivenciaRealPct = poblacionBase > 0
        ? ((poblacionProbable / poblacionBase) * 100.0).clamp(0.0, 120.0)
        : 100.0;

    // 2. Costos reales de semilla y alimento en el estanque/lote
    final pondFeedRecords = feedingRecords
        .where((r) =>
            r.estanqueId == pond.id &&
            (batch == null || r.loteId == batch.id || r.loteId.isEmpty))
        .toList();
    final double feedKgFromRecords =
        pondFeedRecords.fold(0.0, (s, r) => s + r.cantidadConsumidaKg);
    final double feedCostFromRecords =
        pondFeedRecords.fold(0.0, (s, r) => s + r.costoCalculado);

    final double costoSemilla = batch != null ? batch.costoInicialAlevinos : 0.0;
    final double costoAlimento =
        (batch != null && batch.costoAcumuladoInsumos > 0)
            ? batch.costoAcumuladoInsumos
            : (feedCostFromRecords > 0
                ? feedCostFromRecords
                : math.max(0.0, pond.costoAcumuladoBiologico - costoSemilla));

    final double alimentoTotalKg =
        (batch != null && batch.alimentoAcumuladoKg > 0)
            ? batch.alimentoAcumuladoKg
            : (feedKgFromRecords > 0
                ? feedKgFromRecords
                : (costoAlimento > 0 ? costoAlimento / 3500.0 : 0.0));

    final double costoUnitarioAlevino =
        (batch != null && batch.cantidadInicialPeces > 0)
            ? (costoSemilla / batch.cantidadInicialPeces)
            : 0.0;
    final double costoPromedioKgAlimento =
        (alimentoTotalKg > 0 && costoAlimento > 0)
            ? (costoAlimento / alimentoTotalKg)
            : 3500.0;

    // 3. Cuantificación económica triple de la mortalidad oculta
    final double perdidaAlevinoCop =
        mortalidadOcultaPeces * costoUnitarioAlevino;

    // Biomasa fantasma media alimentada durante el ciclo (factor 0.5 de progresión media)
    final double biomasaOcultaMediaKg =
        (mortalidadOcultaPeces * (safePesoPromedioG / 1000.0)) * 0.5;
    final double alimentoPerdidoKg = alimentoTotalKg > 0
        ? math.min(alimentoTotalKg * 0.45, biomasaOcultaMediaKg * fcaObjetivo)
        : 0.0;
    final double perdidaAlimentoCop =
        alimentoPerdidoKg * costoPromedioKgAlimento;
    final double capitalHundidoPerdidoCop =
        perdidaAlevinoCop + perdidaAlimentoCop;

    final double biomasaNoCosechadaKg =
        (mortalidadOcultaPeces * safePesoPromedioG) / 1000.0;
    final double ventaNoPercibidaCop = biomasaNoCosechadaKg * safePrecioKg;

    // 4. Análisis de FCA Real + Calidad de Agua
    final double biomasaInicialKg = batch?.biomasaInicialKg ?? 0.0;
    final double gananciaNetaBiomasaKg =
        math.max(0.1, safeBiomasaVendida - biomasaInicialKg);
    final double fcaReal =
        alimentoTotalKg > 0 ? (alimentoTotalKg / gananciaNetaBiomasaKg) : 0.0;

    final pondWater = waterParameters
        .where((w) =>
            w.estanqueId == pond.id &&
            (batch == null ||
                !w.fecha.isBefore(
                    batch.fechaSiembra.subtract(const Duration(days: 1)))))
        .toList();
    final int readingsCount = pondWater.length;
    final int criticalO2 = pondWater
        .where((w) =>
            w.isOxygenCritical || (w.oxigenoMgL != null && w.oxigenoMgL! < 4.0))
        .length;
    final int criticalPh = pondWater
        .where((w) =>
            w.isPhCritical || (w.ph != null && (w.ph! < 6.5 || w.ph! > 8.5)))
        .length;
    final int criticalNitrogen = pondWater
        .where((w) => w.isAmmoniaCritical || w.isNitriteCritical)
        .length;
    final int totalCriticalWater = criticalO2 + criticalPh + criticalNitrogen;

    final int minExpectedReadings = math.max(5, (diasCultivo / 14).floor());
    final WaterCoverageStatus waterStatus;
    if (readingsCount < minExpectedReadings) {
      waterStatus = WaterCoverageStatus.insufficient;
    } else if (totalCriticalWater > 0) {
      waterStatus = WaterCoverageStatus.withAlerts;
    } else {
      waterStatus = WaterCoverageStatus.optimal;
    }

    final String waterMessage;
    if (waterStatus == WaterCoverageStatus.insufficient) {
      waterMessage = readingsCount == 0
          ? 'No hay análisis de calidad de agua registrados en este estanque. Medir Oxígeno, pH y Temperatura es uno de los eslabones más importantes para proteger la conversión y evitar bajas silenciosas.'
          : 'Solo registraste $readingsCount análisis de agua en $diasCultivo días. Reforzar este eslabón crítico permite detectar hipoxias nocturnas o variaciones de pH antes de perder alimento y peces.';
    } else if (waterStatus == WaterCoverageStatus.withAlerts) {
      final causas = <String>[
        if (criticalO2 > 0) '$criticalO2 lectura(s) de oxígeno bajo (<4 mg/L)',
        if (criticalPh > 0) '$criticalPh desviación(es) de pH',
        if (criticalNitrogen > 0) '$criticalNitrogen pico(s) de amonio/nitritos',
      ].join(', ');
      waterMessage =
          'Se detectaron eventos fisicoquímicos ($causas) que reducen el apetito y la asimilación muscular del alimento.';
    } else {
      waterMessage =
          'Monitoreo constante ($readingsCount lecturas) con oxígeno y pH en equilibrio durante el ciclo.';
    }

    final String fcaMessage;
    if (fcaReal <= 0.0) {
      fcaMessage =
          'Registra raciones de alimento en Bitácora para auditar la conversión alimenticia real del lote.';
    } else if (fcaReal <= fcaObjetivo * 1.06) {
      fcaMessage =
          'Conversión eficiente (${fcaReal.toStringAsFixed(2)}:1 frente a meta ${fcaObjetivo.toStringAsFixed(2)}:1): el alimento se transformó adecuadamente en biomasa comercial.';
    } else {
      final factores = <String>[
        if (mortalidadOcultaPct >= 5.0)
          'sobre-racionamiento hacia $mortalidadOcultaPeces peces no descontados (${mortalidadOcultaPct.toStringAsFixed(1)}% mortalidad oculta)',
        if (totalCriticalWater > 0)
          'estrés por calidad de agua que frenó la digestión',
        if (waterStatus == WaterCoverageStatus.insufficient)
          'posibles caídas de oxígeno no detectadas por falta de mediciones de agua',
      ];
      final detalle = factores.isNotEmpty
          ? factores.join(' y ')
          : 'ajuste de tablas de ración o desperdicio físico en alimentación';
      fcaMessage =
          'El FCA subió a ${fcaReal.toStringAsFixed(2)}:1 (meta ${fcaObjetivo.toStringAsFixed(2)}:1), influido principalmente por $detalle.';
    }

    // 5. Estructura de Costos y Gastos en el Estanque (Directos + Prorrateados justos)
    // ART-04 Fix: si el estanque ya fue cosechado (pond.biomasaKg == 0), totalBiomasaGranjaKg
    // ya no incluye su biomasa. Sumamos biomasaOtrosEstanques + refPondBiomass para evitar
    // asignarle erróneamente el 100% del OPEX de toda la granja.
    final double biomasaOtrosEstanques =
        math.max(0.0, totalBiomasaGranjaKg - pond.biomasaKg);
    final double refPondBiomass =
        pond.biomasaKg > 0 ? pond.biomasaKg : safeBiomasaVendida;
    final double refFarmBiomass = biomasaOtrosEstanques + refPondBiomass;
    final double pesoBiomasa = refFarmBiomass > 0
        ? (refPondBiomass / refFarmBiomass).clamp(0.0, 1.0)
        : 1.0;

    double jornalesDirectosEstanque = 0.0;
    double jornalesGeneralesGranja = 0.0;
    for (final j in jornalesGranja) {
      if (j.estanqueId == pond.id) {
        jornalesDirectosEstanque += j.totalPagado;
      } else if (j.estanqueId == null || j.estanqueId!.isEmpty) {
        jornalesGeneralesGranja += j.totalPagado;
      }
    }

    final double manoObraProrrateada =
        (totalNominaFijaGranja + jornalesGeneralesGranja) * pesoBiomasa;
    final double manoObraTotal =
        jornalesDirectosEstanque + manoObraProrrateada;

    final double capexCiclo = (depreciacionDiariaCapex != null &&
            depreciacionDiariaCapex > 0)
        ? (depreciacionDiariaCapex * diasCultivo)
        : totalDepreciacionCapexMes;
    final double energiaYCapex = (totalEnergiaGranja + capexCiclo) * pesoBiomasa;

    final double costoTotalEstanque =
        costoSemilla + costoAlimento + manoObraTotal + energiaYCapex;

    final double cpkRealFinal = safeBiomasaVendida > 0
        ? (costoTotalEstanque / safeBiomasaVendida)
        : 0.0;
    final double cpkManoObra =
        safeBiomasaVendida > 0 ? (manoObraTotal / safeBiomasaVendida) : 0.0;

    final double denomCosto =
        costoTotalEstanque > 0 ? costoTotalEstanque : 1.0;
    final double pctAlimento =
        (costoAlimento / denomCosto * 100.0).clamp(0.0, 100.0);
    final double pctSemilla =
        (costoSemilla / denomCosto * 100.0).clamp(0.0, 100.0);
    final double pctManoObra =
        (manoObraTotal / denomCosto * 100.0).clamp(0.0, 100.0);
    final double pctEnergiaCapex =
        (energiaYCapex / denomCosto * 100.0).clamp(0.0, 100.0);

    final bool hasHighLaborAlert =
        costoTotalEstanque > 0 && pctManoObra > 18.0;
    final String laborDiagnosticMessage = hasHighLaborAlert
        ? 'La mano de obra representa el ${pctManoObra.toStringAsFixed(1)}% del costo del estanque. Evalúa optimizar tiempos de alimentación, programación de cuadrillas o automatización.'
        : 'Mano de obra saludable (${pctManoObra.toStringAsFixed(1)}% del costo total): buena relación entre esfuerzo operativo y biomasa cosechada.';

    // 6. Resultados Comerciales Reales (conciliados sin pérdida por redondeo con FishSales)
    final double avgSalesPriceVivo =
        salesVivoKg > 0 ? (salesIngresosCop / salesVivoKg) : 0.0;
    final bool matchesSalesRevenue =
        matchesSalesBiomass && (safePrecioKg - avgSalesPriceVivo).abs() <= 5.0;

    final double ingresoRealVentaCop = matchesSalesRevenue
        ? salesIngresosCop
        : (safeBiomasaVendida * safePrecioKg);
    final double utilidadRealCop = ingresoRealVentaCop - costoTotalEstanque;
    final double margenRealPct = ingresoRealVentaCop > 0
        ? (utilidadRealCop / ingresoRealVentaCop * 100.0)
        : 0.0;

    // 7. Score de Estabilidad Productiva (0..100)
    final double scoreSupervivencia =
        ((supervivenciaRealPct.clamp(50.0, 96.0) - 50.0) / 46.0) * 35.0;
    final double scoreFca = fcaReal <= 0
        ? 18.0
        : (1.0 - ((fcaReal - fcaObjetivo).clamp(0.0, 0.9) / 0.9)) * 30.0;
    final double scoreAgua = switch (waterStatus) {
      WaterCoverageStatus.optimal => 15.0,
      WaterCoverageStatus.withAlerts => 8.0,
      WaterCoverageStatus.insufficient => 4.0,
    };
    final double scoreFinanciero =
        (((margenRealPct.clamp(-10.0, 35.0) + 10.0) / 45.0) * 14.0) +
            (hasHighLaborAlert ? 1.0 : 6.0);

    final int scoreEstabilidad =
        (scoreSupervivencia + scoreFca + scoreAgua + scoreFinanciero)
            .round()
            .clamp(0, 100);

    final String etiquetaEstabilidad = scoreEstabilidad >= 80
        ? 'Producción Muy Estable'
        : (scoreEstabilidad >= 62
            ? 'Estabilidad Moderada'
            : 'Requiere Ajustes');

    final String resumenEstabilidad = scoreEstabilidad >= 80
        ? 'Ciclo consistente con buen aprovechamiento biológico y margen saludable.'
        : (scoreEstabilidad >= 62
            ? 'Ciclo rentable con oportunidades puntuales en conversión, agua o control de bajas.'
            : 'Se detectaron fugas importantes en mortalidad oculta, conversión o estructura de costos.');

    // 8. Resaltado del Comportamiento Positivo del Estanque
    final fortalezas = <String>[];
    if (activeSales.isNotEmpty && matchesSalesBiomass) {
      fortalezas.add(
        'Conciliado con ${activeSales.length} despacho${activeSales.length == 1 ? '' : 's'} de FishSales',
      );
    }
    if (superavitPeces > 0) {
      fortalezas.add(
        'Cero mortalidad oculta (+$superavitPeces peces sobre lo estimado)',
      );
    } else if (supervivenciaRealPct >= 88.0 ||
        (batch != null && mortalidadOcultaPct <= 3.5)) {
      fortalezas.add(
        'Alta supervivencia real (${supervivenciaRealPct.toStringAsFixed(1)}%)',
      );
    }
    if (fcaReal > 0 && fcaReal <= fcaObjetivo * 1.08) {
      fortalezas.add(
        'Conversión alimenticia eficiente (${fcaReal.toStringAsFixed(2)}:1)',
      );
    }
    if (safePesoPromedioG >= pesoMetaCosechaG * 0.92) {
      fortalezas.add(
        'Excelente talla comercial (${safePesoPromedioG.toStringAsFixed(0)} g/pez)',
      );
    }
    if (waterStatus == WaterCoverageStatus.optimal) {
      fortalezas.add('Disciplina ejemplar en monitoreo de calidad de agua');
    }
    if (!hasHighLaborAlert && costoTotalEstanque > 0) {
      fortalezas.add(
        'Mano de obra bien controlada (${pctManoObra.toStringAsFixed(1)}% del costo)',
      );
    }
    if (utilidadRealCop > 0 && margenRealPct >= 20.0) {
      fortalezas.add(
        'Rentabilidad neta sólida (+${margenRealPct.toStringAsFixed(1)}% margen)',
      );
    }
    if (fortalezas.isEmpty && safeBiomasaVendida > 0) {
      fortalezas.add(
        'Cosecha efectiva de ${safeBiomasaVendida.toStringAsFixed(0)} Kg lista para trazabilidad financiera',
      );
    }

    return PondLiquidationReport(
      pondId: pond.id,
      pondName: pond.nombreLimpio,
      batchId: batch?.id,
      batchCode: batch?.codigoLote ?? pond.sigla,
      especie: especie,
      diasCultivo: diasCultivo,
      biomasaRealVendidaKg: safeBiomasaVendida,
      pesoArregladoTotalKg: pesoArregladoTotalKg,
      mermaTotalKg: mermaTotalKg,
      mermaTotalPct: mermaTotalPct,
      pesoPromedioFinalG: safePesoPromedioG,
      precioVentaKg: safePrecioKg,
      despachosVinculadosCount: matchesSalesBiomass ? activeSales.length : 0,
      ingresosFishSalesCop: salesIngresosCop,
      porCobrarFishSalesCop: salesPorCobrarCop,
      pecesCosechadosReales: salesPecesContados,
      usaConteoRealFishSales: usaConteoRealFishSales,
      poblacionSembradaBase: poblacionBase,
      mortalidadReportadaPeces: mortalidadReportada,
      poblacionEsperadaViva: poblacionEsperada,
      poblacionProbableFinal: poblacionProbable,
      mortalidadOcultaPeces: mortalidadOcultaPeces,
      superavitPeces: superavitPeces,
      mortalidadOcultaPct: mortalidadOcultaPct,
      supervivenciaRealPct: supervivenciaRealPct,
      perdidaAlevinoCop: perdidaAlevinoCop,
      alimentoPerdidoKg: alimentoPerdidoKg,
      perdidaAlimentoCop: perdidaAlimentoCop,
      capitalHundidoPerdidoCop: capitalHundidoPerdidoCop,
      biomasaNoCosechadaKg: biomasaNoCosechadaKg,
      ventaNoPercibidaCop: ventaNoPercibidaCop,
      alimentoTotalKg: alimentoTotalKg,
      fcaReal: fcaReal,
      fcaObjetivo: fcaObjetivo,
      waterCoverageStatus: waterStatus,
      waterReadingsCount: readingsCount,
      criticalOxygenEvents: criticalO2,
      criticalPhEvents: criticalPh,
      criticalNitrogenEvents: criticalNitrogen,
      fcaDiagnosticMessage: fcaMessage,
      waterRecommendationMessage: waterMessage,
      costoSemilla: costoSemilla,
      costoAlimento: costoAlimento,
      costoManoObraDirecta: jornalesDirectosEstanque,
      costoManoObraProrrateada: manoObraProrrateada,
      costoManoObraTotal: manoObraTotal,
      costoEnergiaYCapex: energiaYCapex,
      costoTotalEstanque: costoTotalEstanque,
      cpkRealFinal: cpkRealFinal,
      cpkManoObra: cpkManoObra,
      pctAlimento: pctAlimento,
      pctSemilla: pctSemilla,
      pctManoObra: pctManoObra,
      pctEnergiaCapex: pctEnergiaCapex,
      hasHighLaborAlert: hasHighLaborAlert,
      laborDiagnosticMessage: laborDiagnosticMessage,
      ingresoRealVentaCop: ingresoRealVentaCop,
      utilidadRealCop: utilidadRealCop,
      margenRealPct: margenRealPct,
      scoreEstabilidad: scoreEstabilidad,
      etiquetaEstabilidad: etiquetaEstabilidad,
      resumenEstabilidad: resumenEstabilidad,
      fortalezasPositivas: fortalezas.take(4).toList(),
    );
  }
}
