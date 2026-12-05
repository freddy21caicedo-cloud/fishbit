import 'dart:math' as math;
import 'package:fishbit_finance/modules/ponds_batches/domain/models/fish_batch.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/batch_sale.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/client.dart';

/// Resultado inmutable y 100% puro de la simulación en vivo de un despacho en FishSales.
class SaleDraftEvaluation {
  final int cantidadPeces;
  final double pesoVivoKg;
  final double pesoArregladoKg;
  final double mermaKg;
  final double mermaPct;
  final double mermaGPpe;
  final double pesoPromedioG;
  final double baseKgFacturar;
  final double precioUnitarioKg;
  final double ingresoBruto;
  final double cpkDirectoEstabilizado;
  final double cogs;
  final double utilidadNeta;
  final double margenPct;
  final double remanenteBiomasaKg;
  final int remanentePeces;
  final bool esCosechaTotal;
  final bool superaBiomasaDisponible;
  final bool superaPecesDisponibles;
  final bool bloqueadoPorRetiroIca;

  const SaleDraftEvaluation({
    required this.cantidadPeces,
    required this.pesoVivoKg,
    required this.pesoArregladoKg,
    required this.mermaKg,
    required this.mermaPct,
    required this.mermaGPpe,
    required this.pesoPromedioG,
    required this.baseKgFacturar,
    required this.precioUnitarioKg,
    required this.ingresoBruto,
    required this.cpkDirectoEstabilizado,
    required this.cogs,
    required this.utilidadNeta,
    required this.margenPct,
    required this.remanenteBiomasaKg,
    required this.remanentePeces,
    required this.esCosechaTotal,
    required this.superaBiomasaDisponible,
    required this.superaPecesDisponibles,
    required this.bloqueadoPorRetiroIca,
  });

  bool get canSubmit =>
      pesoVivoKg > 0 &&
      cantidadPeces > 0 &&
      precioUnitarioKg > 0 &&
      !superaBiomasaDisponible &&
      !superaPecesDisponibles &&
      !bloqueadoPorRetiroIca;
}

/// Resumen inmutable de KPIs comerciales (aplicable al estado global o a filtros activos).
class SalesMetricsSummary {
  final int totalDespachos;
  final double totalIngresosBrutos;
  final double totalRecaudadoCop;
  final double totalPorCobrarCop;
  final int despachosPorCobrarCount;
  final double totalCogs;
  final double totalUtilidadNeta;
  final double totalBiomasaVivaKg;
  final double totalPesoArregladoKg;
  final double totalMermaKg;
  final int totalPecesVendidos;
  final double margenNetoPromedioPct;
  final double mermaPromedioPct;
  final double ticketPromedioCop;
  final double precioPromedioVivoKg;

  const SalesMetricsSummary({
    this.totalDespachos = 0,
    this.totalIngresosBrutos = 0.0,
    this.totalRecaudadoCop = 0.0,
    this.totalPorCobrarCop = 0.0,
    this.despachosPorCobrarCount = 0,
    this.totalCogs = 0.0,
    this.totalUtilidadNeta = 0.0,
    this.totalBiomasaVivaKg = 0.0,
    this.totalPesoArregladoKg = 0.0,
    this.totalMermaKg = 0.0,
    this.totalPecesVendidos = 0,
    this.margenNetoPromedioPct = 0.0,
    this.mermaPromedioPct = 0.0,
    this.ticketPromedioCop = 0.0,
    this.precioPromedioVivoKg = 0.0,
  });

  factory SalesMetricsSummary.fromSales(List<BatchSale> rawSales) {
    final active = rawSales.where((s) => !s.anulada).toList();
    if (active.isEmpty) return const SalesMetricsSummary();

    double ingresos = 0.0;
    double recaudado = 0.0;
    double porCobrar = 0.0;
    int porCobrarCount = 0;
    double cogs = 0.0;
    double utilidad = 0.0;
    double vivoKg = 0.0;
    double arregladoKg = 0.0;
    double mermaKg = 0.0;
    int peces = 0;

    for (final s in active) {
      ingresos += s.ingresoBruto;
      if (s.isPagado) {
        recaudado += s.ingresoBruto;
      } else {
        porCobrar += s.ingresoBruto;
        porCobrarCount++;
      }
      cogs += s.cogs;
      utilidad += s.utilidadNeta;
      vivoKg += s.effectivePesoVivoKg;
      arregladoKg += s.effectivePesoArregladoKg;
      mermaKg += s.mermaKg;
      peces += s.cantidadPeces;
    }

    return SalesMetricsSummary(
      totalDespachos: active.length,
      totalIngresosBrutos: ingresos,
      totalRecaudadoCop: recaudado,
      totalPorCobrarCop: porCobrar,
      despachosPorCobrarCount: porCobrarCount,
      totalCogs: cogs,
      totalUtilidadNeta: utilidad,
      totalBiomasaVivaKg: vivoKg,
      totalPesoArregladoKg: arregladoKg,
      totalMermaKg: mermaKg,
      totalPecesVendidos: peces,
      margenNetoPromedioPct: ingresos > 0 ? (utilidad / ingresos) * 100.0 : 0.0,
      mermaPromedioPct: vivoKg > 0 ? (mermaKg / vivoKg) * 100.0 : 0.0,
      ticketPromedioCop: ingresos / active.length,
      precioPromedioVivoKg: vivoKg > 0 ? (ingresos / vivoKg) : 0.0,
    );
  }
}

/// Ficha comercial agregada de cada comprador para el Mini-CRM de FishSales.
class ClientCommercialSummary {
  final Client client;
  final int comprasCount;
  final double totalCompradoCop;
  final double saldoPendienteCop;
  final double totalKgComprados;
  final DateTime? ultimaCompra;

  const ClientCommercialSummary({
    required this.client,
    required this.comprasCount,
    required this.totalCompradoCop,
    required this.saldoPendienteCop,
    required this.totalKgComprados,
    this.ultimaCompra,
  });
}

/// Motor puro de dominio para cálculos de cosecha, raleos parciales, mermas y cartera.
class HarvestSaleCalculator {
  const HarvestSaleCalculator._();

  /// Calcula el CPK directo del lote estabilizado frente a raleos (cosechas parciales).
  /// Divide el costo acumulado del lote entre la biomasa total producida (remanente + ya vendida),
  /// evitando que el 2.º o 3.er despesque parcial infle artificialmente el costo por kilo.
  static double calculateStabilizedDirectCpk({
    required FishBatch batch,
    required List<BatchSale> existingSales,
  }) {
    final previousVivoKg = existingSales
        .where((s) => !s.anulada && s.loteId == batch.id)
        .fold<double>(0.0, (sum, s) => sum + s.effectivePesoVivoKg);

    final totalProducedBiomassKg = batch.biomasaActualKg + previousVivoKg;
    if (totalProducedBiomassKg > 0 && batch.costoTotal > 0) {
      return batch.costoTotal / totalProducedBiomassKg;
    }
    return batch.cpk;
  }

  /// Estima automáticamente la cantidad de peces a partir del peso vivo en báscula
  /// usando el peso promedio actual del lote (cero calculadora manual en campo).
  static int estimateFishCount({
    required double pesoVivoKg,
    required double batchAvgWeightG,
    int? maxAvailableFish,
  }) {
    if (pesoVivoKg <= 0 || batchAvgWeightG <= 0) return 0;
    final raw = ((pesoVivoKg * 1000.0) / batchAvgWeightG).round();
    final safe = math.max(1, raw);
    if (maxAvailableFish != null && maxAvailableFish > 0) {
      return math.min(safe, maxAvailableFish);
    }
    return safe;
  }

  /// Estima el peso vivo en Kg cuando el operario ingresa cantidad de peces contados.
  static double estimateLiveWeightKg({
    required int fishCount,
    required double batchAvgWeightG,
    double? maxAvailableKg,
  }) {
    if (fishCount <= 0 || batchAvgWeightG <= 0) return 0.0;
    final raw = (fishCount * batchAvgWeightG) / 1000.0;
    if (maxAvailableKg != null && maxAvailableKg > 0) {
      return math.min(raw, maxAvailableKg);
    }
    return raw;
  }

  /// Calcula el peso arreglado a partir del peso vivo y el porcentaje de merma.
  static double computeCleanWeightKg({
    required double pesoVivoKg,
    required SalePresentation presentation,
    required double mermaPct,
  }) {
    if (pesoVivoKg <= 0) return 0.0;
    if (presentation == SalePresentation.vivo) return pesoVivoKg;
    final safePct = mermaPct.clamp(0.0, 95.0);
    final mermaKg = pesoVivoKg * (safePct / 100.0);
    return (pesoVivoKg - mermaKg).clamp(0.0, pesoVivoKg);
  }

  /// Evalúa un borrador de venta en tiempo real sin mutar estado ni acoplar widgets.
  static SaleDraftEvaluation evaluateDraft({
    required FishBatch? batch,
    required SalePresentation presentation,
    required int cantidadPeces,
    required double pesoVivoKg,
    required double pesoArregladoInputKg,
    required String baseCobro,
    required double precioUnitarioKg,
    List<BatchSale> existingSales = const [],
  }) {
    final safeVivo = math.max(0.0, pesoVivoKg);
    final safePeces = math.max(0, cantidadPeces);
    final safePrecio = math.max(0.0, precioUnitarioKg);

    final effectiveArreglado = presentation == SalePresentation.vivo
        ? safeVivo
        : pesoArregladoInputKg.clamp(0.0, safeVivo);

    final mermaKg = (safeVivo - effectiveArreglado).clamp(0.0, safeVivo);
    final mermaPct = safeVivo > 0 ? (mermaKg / safeVivo) * 100.0 : 0.0;
    final mermaGPpe = safePeces > 0 ? (mermaKg * 1000.0) / safePeces : 0.0;
    final pesoPromG = (safePeces > 0 && safeVivo > 0)
        ? (safeVivo * 1000.0) / safePeces
        : (batch?.pesoActualGramos ?? 0.0);

    final baseKg = baseCobro == 'peso_arreglado' ? effectiveArreglado : safeVivo;
    final ingresoBruto = baseKg * safePrecio;

    final cpkDirecto = batch != null
        ? calculateStabilizedDirectCpk(
            batch: batch,
            existingSales: existingSales,
          )
        : 0.0;

    final cogs = safeVivo * cpkDirecto;
    final utilidadNeta = ingresoBruto - cogs;
    final margenPct =
        ingresoBruto > 0 ? (utilidadNeta / ingresoBruto) * 100.0 : 0.0;

    final disponibleKg = batch?.biomasaActualKg ?? 0.0;
    final disponiblePeces = batch?.cantidadActualPeces ?? 0;

    // Tolerancia de 0.5 kg en báscula de campo para redondeos de pesaje
    final superaBiomasa =
        batch != null && disponibleKg > 0 && safeVivo > (disponibleKg + 0.5);
    final superaPeces =
        batch != null && disponiblePeces > 0 && safePeces > disponiblePeces;

    final remanenteKg =
        batch != null ? math.max(0.0, disponibleKg - safeVivo) : 0.0;
    final remanentePeces =
        batch != null ? math.max(0, disponiblePeces - safePeces) : 0;

    final esCosechaTotal = batch != null &&
        safeVivo > 0 &&
        !superaBiomasa &&
        (remanenteKg <= 5.0 || remanentePeces <= 0);

    return SaleDraftEvaluation(
      cantidadPeces: safePeces,
      pesoVivoKg: safeVivo,
      pesoArregladoKg: effectiveArreglado,
      mermaKg: mermaKg,
      mermaPct: mermaPct,
      mermaGPpe: mermaGPpe,
      pesoPromedioG: pesoPromG,
      baseKgFacturar: baseKg,
      precioUnitarioKg: safePrecio,
      ingresoBruto: ingresoBruto,
      cpkDirectoEstabilizado: cpkDirecto,
      cogs: cogs,
      utilidadNeta: utilidadNeta,
      margenPct: margenPct,
      remanenteBiomasaKg: remanenteKg,
      remanentePeces: remanentePeces,
      esCosechaTotal: esCosechaTotal,
      superaBiomasaDisponible: superaBiomasa,
      superaPecesDisponibles: superaPeces,
      bloqueadoPorRetiroIca: batch?.enPeriodoRetiro ?? false,
    );
  }

  /// Construye el directorio consolidado de compradores (registrados + ocasionales con historial).
  static List<ClientCommercialSummary> buildClientSummaries({
    required List<Client> clients,
    required List<BatchSale> sales,
  }) {
    final activeSales = sales.where((s) => !s.anulada).toList();
    final summaries = <ClientCommercialSummary>[];
    final matchedSaleIds = <String>{};

    for (final c in clients) {
      final cNit = c.cedulaNit?.trim().toLowerCase() ?? '';
      final cName = c.nombre.trim().toLowerCase();

      final clientSales = activeSales.where((s) {
        if (s.clienteId != null && s.clienteId == c.id) return true;
        if (cNit.isNotEmpty &&
            (s.clienteCedulaNit?.trim().toLowerCase() ?? '') == cNit) {
          return true;
        }
        return s.clienteNombre.trim().toLowerCase() == cName;
      }).toList();

      for (final cs in clientSales) {
        matchedSaleIds.add(cs.id);
      }

      DateTime? lastDate;
      double totalCop = 0.0;
      double pendingCop = 0.0;
      double totalKg = 0.0;

      for (final cs in clientSales) {
        totalCop += cs.ingresoBruto;
        if (cs.isPendienteCobro) pendingCop += cs.ingresoBruto;
        totalKg += cs.effectivePesoVivoKg;
        if (lastDate == null || cs.creadoEn.isAfter(lastDate)) {
          lastDate = cs.creadoEn;
        }
      }

      summaries.add(
        ClientCommercialSummary(
          client: c,
          comprasCount: clientSales.length,
          totalCompradoCop: totalCop,
          saldoPendienteCop: pendingCop,
          totalKgComprados: totalKg,
          ultimaCompra: lastDate,
        ),
      );
    }

    // Ordenar primero quienes tienen saldo pendiente en cartera, luego mayor volumen comprado
    summaries.sort((a, b) {
      if (a.saldoPendienteCop != b.saldoPendienteCop) {
        return b.saldoPendienteCop.compareTo(a.saldoPendienteCop);
      }
      return b.totalCompradoCop.compareTo(a.totalCompradoCop);
    });

    return summaries;
  }
}
