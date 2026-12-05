/// Nivel cualitativo del diagnóstico de calidad de agua durante el ciclo
enum WaterCoverageStatus {
  insufficient, // Menos de 5 mediciones o muy baja cobertura
  withAlerts,   // Suficientes mediciones, pero con eventos críticos detectados
  optimal,      // Monitoreo constante y parámetros estables
}

/// Resultado analítico en vivo del Liquidador de Estanques (inmutable y 100% puro)
class PondLiquidationReport {
  final String pondId;
  final String pondName;
  final String? batchId;
  final String batchCode;
  final String especie;
  final int diasCultivo;

  // Entradas reales de cierre y conciliación con FishSales
  final double biomasaRealVendidaKg;
  final double pesoArregladoTotalKg;
  final double mermaTotalKg;
  final double mermaTotalPct;
  final double pesoPromedioFinalG;
  final double precioVentaKg;
  final int despachosVinculadosCount;
  final double ingresosFishSalesCop;
  final double porCobrarFishSalesCop;
  final int pecesCosechadosReales;
  final bool usaConteoRealFishSales;

  // Balance poblacional
  final int poblacionSembradaBase;
  final int mortalidadReportadaPeces;
  final int poblacionEsperadaViva;
  final int poblacionProbableFinal;
  final int mortalidadOcultaPeces;
  final int superavitPeces; // > 0 cuando población real supera la esperada
  final double mortalidadOcultaPct;
  final double supervivenciaRealPct;

  // Impacto económico de la mortalidad oculta
  final double perdidaAlevinoCop;
  final double alimentoPerdidoKg;
  final double perdidaAlimentoCop;
  final double capitalHundidoPerdidoCop; // Alevino + Alimento perdido
  final double biomasaNoCosechadaKg;
  final double ventaNoPercibidaCop; // Ingreso potencial dejado de percibir

  // Eficiencia nutricional (FCA) y Calidad de Agua
  final double alimentoTotalKg;
  final double fcaReal;
  final double fcaObjetivo;
  final WaterCoverageStatus waterCoverageStatus;
  final int waterReadingsCount;
  final int criticalOxygenEvents;
  final int criticalPhEvents;
  final int criticalNitrogenEvents;
  final String fcaDiagnosticMessage;
  final String waterRecommendationMessage;

  // Estructura e impacto de costos en el estanque
  final double costoSemilla;
  final double costoAlimento;
  final double costoManoObraDirecta;
  final double costoManoObraProrrateada;
  final double costoManoObraTotal;
  final double costoEnergiaYCapex;
  final double costoTotalEstanque;
  final double cpkRealFinal;
  final double cpkManoObra;
  final double pctAlimento;
  final double pctSemilla;
  final double pctManoObra;
  final double pctEnergiaCapex;
  final bool hasHighLaborAlert;
  final String laborDiagnosticMessage;

  // Resultados comerciales reales
  final double ingresoRealVentaCop;
  final double utilidadRealCop;
  final double margenRealPct;

  // Estabilidad y fortalezas positivas
  final int scoreEstabilidad; // 0..100
  final String etiquetaEstabilidad;
  final String resumenEstabilidad;
  final List<String> fortalezasPositivas;

  const PondLiquidationReport({
    required this.pondId,
    required this.pondName,
    this.batchId,
    required this.batchCode,
    required this.especie,
    required this.diasCultivo,
    required this.biomasaRealVendidaKg,
    this.pesoArregladoTotalKg = 0.0,
    this.mermaTotalKg = 0.0,
    this.mermaTotalPct = 0.0,
    required this.pesoPromedioFinalG,
    required this.precioVentaKg,
    this.despachosVinculadosCount = 0,
    this.ingresosFishSalesCop = 0.0,
    this.porCobrarFishSalesCop = 0.0,
    this.pecesCosechadosReales = 0,
    this.usaConteoRealFishSales = false,
    required this.poblacionSembradaBase,
    required this.mortalidadReportadaPeces,
    required this.poblacionEsperadaViva,
    required this.poblacionProbableFinal,
    required this.mortalidadOcultaPeces,
    required this.superavitPeces,
    required this.mortalidadOcultaPct,
    required this.supervivenciaRealPct,
    required this.perdidaAlevinoCop,
    required this.alimentoPerdidoKg,
    required this.perdidaAlimentoCop,
    required this.capitalHundidoPerdidoCop,
    required this.biomasaNoCosechadaKg,
    required this.ventaNoPercibidaCop,
    required this.alimentoTotalKg,
    required this.fcaReal,
    required this.fcaObjetivo,
    required this.waterCoverageStatus,
    required this.waterReadingsCount,
    required this.criticalOxygenEvents,
    required this.criticalPhEvents,
    required this.criticalNitrogenEvents,
    required this.fcaDiagnosticMessage,
    required this.waterRecommendationMessage,
    required this.costoSemilla,
    required this.costoAlimento,
    required this.costoManoObraDirecta,
    required this.costoManoObraProrrateada,
    required this.costoManoObraTotal,
    required this.costoEnergiaYCapex,
    required this.costoTotalEstanque,
    required this.cpkRealFinal,
    required this.cpkManoObra,
    required this.pctAlimento,
    required this.pctSemilla,
    required this.pctManoObra,
    required this.pctEnergiaCapex,
    required this.hasHighLaborAlert,
    required this.laborDiagnosticMessage,
    required this.ingresoRealVentaCop,
    required this.utilidadRealCop,
    required this.margenRealPct,
    required this.scoreEstabilidad,
    required this.etiquetaEstabilidad,
    required this.resumenEstabilidad,
    required this.fortalezasPositivas,
  });
}

/// Acta persistida de cierre / auditoría de liquidación de estanque en Supabase (`public.liquidaciones_estanques`)
class PondLiquidationRecord {
  final String id;
  final String empresaId;
  final String unidadAcuicolaId;
  final String estanqueId;
  final String? loteId;
  final String estanqueNombre;
  final String? codigoLote;
  final String especie;
  final double biomasaRealVendidaKg;
  final double pesoArregladoTotalKg;
  final double mermaTotalKg;
  final double pesoPromedioFinalG;
  final double precioVentaKg;
  final int poblacionEsperada;
  final int poblacionProbableFinal;
  final int pecesCosechadosReales;
  final int mortalidadOcultaPeces;
  final double perdidaAlevinoCop;
  final double perdidaAlimentoCop;
  final double ventaNoPercibidaCop;
  final double fcaReal;
  final double cpkRealFinal;
  final double costoTotalEstanque;
  final double ingresoRealVenta;
  final double ingresosFishSalesCop;
  final int despachosVinculadosCount;
  final double utilidadReal;
  final int scoreEstabilidad;
  final bool cerroLote;
  final String? observaciones;
  final DateTime creadoEn;

  const PondLiquidationRecord({
    required this.id,
    required this.empresaId,
    required this.unidadAcuicolaId,
    required this.estanqueId,
    this.loteId,
    required this.estanqueNombre,
    this.codigoLote,
    required this.especie,
    required this.biomasaRealVendidaKg,
    this.pesoArregladoTotalKg = 0.0,
    this.mermaTotalKg = 0.0,
    required this.pesoPromedioFinalG,
    required this.precioVentaKg,
    required this.poblacionEsperada,
    required this.poblacionProbableFinal,
    this.pecesCosechadosReales = 0,
    required this.mortalidadOcultaPeces,
    required this.perdidaAlevinoCop,
    required this.perdidaAlimentoCop,
    required this.ventaNoPercibidaCop,
    required this.fcaReal,
    required this.cpkRealFinal,
    required this.costoTotalEstanque,
    required this.ingresoRealVenta,
    this.ingresosFishSalesCop = 0.0,
    this.despachosVinculadosCount = 0,
    required this.utilidadReal,
    required this.scoreEstabilidad,
    this.cerroLote = false,
    this.observaciones,
    required this.creadoEn,
  });

  static double _toDouble(Object? raw, [double fallback = 0.0]) {
    if (raw == null) return fallback;
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw.toString().trim()) ?? fallback;
  }

  static int _toInt(Object? raw, [int fallback = 0]) {
    if (raw == null) return fallback;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw.toString().trim()) ?? fallback;
  }

  factory PondLiquidationRecord.fromJson(Map<String, dynamic> json) {
    final bioVendida = _toDouble(json['biomasa_real_vendida_kg']);
    return PondLiquidationRecord(
      id: json['id']?.toString() ?? '',
      empresaId: json['empresa_id']?.toString() ?? '',
      unidadAcuicolaId: json['unidad_acuicola_id']?.toString() ?? '',
      estanqueId: json['estanque_id']?.toString() ?? '',
      loteId: json['lote_id']?.toString(),
      estanqueNombre: json['estanque_nombre']?.toString() ?? 'Estanque',
      codigoLote: json['codigo_lote']?.toString(),
      especie: json['especie']?.toString() ?? 'Tilapia Roja',
      biomasaRealVendidaKg: bioVendida,
      pesoArregladoTotalKg: json['peso_arreglado_total_kg'] != null
          ? _toDouble(json['peso_arreglado_total_kg'])
          : bioVendida,
      mermaTotalKg: _toDouble(json['merma_total_kg']),
      pesoPromedioFinalG: _toDouble(json['peso_promedio_final_g']),
      precioVentaKg: _toDouble(json['precio_venta_kg']),
      poblacionEsperada: _toInt(json['poblacion_esperada']),
      poblacionProbableFinal: _toInt(json['poblacion_probable_final']),
      pecesCosechadosReales: _toInt(json['peces_cosechados_reales']),
      mortalidadOcultaPeces: _toInt(json['mortalidad_oculta_peces']),
      perdidaAlevinoCop: _toDouble(json['perdida_alevino_cop']),
      perdidaAlimentoCop: _toDouble(json['perdida_alimento_cop']),
      ventaNoPercibidaCop: _toDouble(json['venta_no_percibida_cop']),
      fcaReal: _toDouble(json['fca_real']),
      cpkRealFinal: _toDouble(json['cpk_real_final']),
      costoTotalEstanque: _toDouble(json['costo_total_estanque']),
      ingresoRealVenta: _toDouble(json['ingreso_real_venta']),
      ingresosFishSalesCop: _toDouble(json['ingresos_fishsales_cop']),
      despachosVinculadosCount: _toInt(json['despachos_vinculados_count']),
      utilidadReal: _toDouble(json['utilidad_real']),
      scoreEstabilidad: _toInt(json['score_estabilidad']),
      cerroLote: json['cerro_lote'] == true,
      observaciones: json['observaciones']?.toString(),
      creadoEn: json['creado_en'] != null
          ? DateTime.tryParse(json['creado_en'].toString())?.toLocal() ??
              DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'empresa_id': empresaId,
        'unidad_acuicola_id': unidadAcuicolaId,
        'estanque_id': estanqueId,
        if (loteId != null && loteId!.isNotEmpty) 'lote_id': loteId,
        'estanque_nombre': estanqueNombre,
        if (codigoLote != null && codigoLote!.isNotEmpty)
          'codigo_lote': codigoLote,
        'especie': especie,
        'biomasa_real_vendida_kg': biomasaRealVendidaKg,
        'peso_arreglado_total_kg': pesoArregladoTotalKg,
        'merma_total_kg': mermaTotalKg,
        'peso_promedio_final_g': pesoPromedioFinalG,
        'precio_venta_kg': precioVentaKg,
        'poblacion_esperada': poblacionEsperada,
        'poblacion_probable_final': poblacionProbableFinal,
        'peces_cosechados_reales': pecesCosechadosReales,
        'mortalidad_oculta_peces': mortalidadOcultaPeces,
        'perdida_alevino_cop': perdidaAlevinoCop,
        'perdida_alimento_cop': perdidaAlimentoCop,
        'venta_no_percibida_cop': ventaNoPercibidaCop,
        'fca_real': fcaReal,
        'cpk_real_final': cpkRealFinal,
        'costo_total_estanque': costoTotalEstanque,
        'ingreso_real_venta': ingresoRealVenta,
        'ingresos_fishsales_cop': ingresosFishSalesCop,
        'despachos_vinculados_count': despachosVinculadosCount,
        'utilidad_real': utilidadReal,
        'score_estabilidad': scoreEstabilidad,
        'cerro_lote': cerroLote,
        if (observaciones != null && observaciones!.trim().isNotEmpty)
          'observaciones': observaciones!.trim(),
      };
}
