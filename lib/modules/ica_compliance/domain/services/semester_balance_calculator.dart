import 'package:fishbit_finance/modules/ponds_batches/domain/models/fish_batch.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/mortality_record.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/pond.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/transfer_record.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/batch_sale.dart';

/// Balance biológico individual por lote en un semestre calendario ICA (Res. 20186).
/// Ecuación oficial:
/// Población Inicial + Siembras + Traslados Entrantes
///   - Mortalidad - Traslados Salientes - Cosechas = Población Final
class BatchSemesterBalance {
  final String loteId;
  final String codigoLote;
  final String estanqueId;
  final String estanqueNombre;
  final String especie;
  final double volumenEstanqueM3;
  final double pesoPromedioGramos;

  final int poblacionInicial;
  final int siembras;
  final int trasladosEntrantes;
  final int mortalidad;
  final int trasladosSalientes;
  final int cosechasPeces;
  final double cosechasBiomasaKg;

  final int poblacionFinalCalculada;
  final int diferenciaAuditoriaPeces;
  final double biomasaFinalKg;
  final double densidadKgM3;
  final double supervivenciaPct;

  const BatchSemesterBalance({
    required this.loteId,
    required this.codigoLote,
    required this.estanqueId,
    required this.estanqueNombre,
    required this.especie,
    required this.volumenEstanqueM3,
    required this.pesoPromedioGramos,
    required this.poblacionInicial,
    required this.siembras,
    required this.trasladosEntrantes,
    required this.mortalidad,
    required this.trasladosSalientes,
    required this.cosechasPeces,
    required this.cosechasBiomasaKg,
    required this.poblacionFinalCalculada,
    required this.diferenciaAuditoriaPeces,
    required this.biomasaFinalKg,
    required this.densidadKgM3,
    required this.supervivenciaPct,
  });

  int get poblacionFinal => poblacionFinalCalculada > 0 ? poblacionFinalCalculada : 0;

  bool get tieneDescuadre => poblacionFinalCalculada < 0 || diferenciaAuditoriaPeces != 0;
}

/// Consolidado semestral de toda la unidad acuícola
class SemesterBiologicalSummary {
  final int semestre;
  final int anio;
  final DateTime fechaInicio;
  final DateTime fechaFin;
  final List<BatchSemesterBalance> lotes;

  final int poblacionInicialTotal;
  final int siembrasTotales;
  final int trasladosEntrantesTotales;
  final int mortalidadTotal;
  final int trasladosSalientesTotales;
  final int cosechasTotalesPeces;
  final double cosechasTotalesKg;

  final int poblacionFinalTotal;
  final double biomasaFinalTotalKg;
  final double volumenProductivoTotalM3;
  final double densidadPromedioKgM3;
  final double supervivenciaGlobalPct;

  const SemesterBiologicalSummary({
    required this.semestre,
    required this.anio,
    required this.fechaInicio,
    required this.fechaFin,
    required this.lotes,
    required this.poblacionInicialTotal,
    required this.siembrasTotales,
    required this.trasladosEntrantesTotales,
    required this.mortalidadTotal,
    required this.trasladosSalientesTotales,
    required this.cosechasTotalesPeces,
    required this.cosechasTotalesKg,
    required this.poblacionFinalTotal,
    required this.biomasaFinalTotalKg,
    required this.volumenProductivoTotalM3,
    required this.densidadPromedioKgM3,
    required this.supervivenciaGlobalPct,
  });

  String get etiquetaPeriodo =>
      semestre == 1 ? 'Semestre I (Ene – Jun $anio)' : 'Semestre II (Jul – Dic $anio)';

  int get lotesConDescuadre => lotes.where((l) => l.tieneDescuadre).length;
}

class SemesterBalanceCalculator {
  const SemesterBalanceCalculator._();

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool _inRange(DateTime day, DateTime start, DateTime end) {
    return !day.isBefore(start) && !day.isAfter(end);
  }

  static int _resolveSaleFishCount(BatchSale sale, FishBatch batch) {
    if (sale.cantidadPeces > 0) return sale.cantidadPeces;
    final avgG = sale.pesoPromedioG ?? batch.pesoActualGramos;
    if (avgG > 0 && sale.effectivePesoVivoKg > 0) {
      return ((sale.effectivePesoVivoKg * 1000.0) / avgG).round();
    }
    return 0;
  }

  static SemesterBiologicalSummary calculate({
    required int semestre,
    required int anio,
    required List<Pond> ponds,
    required List<FishBatch> batches,
    required List<MortalityRecord> mortalities,
    required List<TransferRecord> transfers,
    required List<BatchSale> sales,
  }) {
    final normalizedSem = semestre == 1 ? 1 : 2;
    final start = DateTime(anio, normalizedSem == 1 ? 1 : 7, 1);
    final end = DateTime(anio, normalizedSem == 1 ? 6 : 12, normalizedSem == 1 ? 30 : 31);

    final pondMap = <String, Pond>{for (final p in ponds) p.id: p};
    final activeSales = sales.where((s) => !s.anulada).toList();

    final batchBalances = <BatchSemesterBalance>[];

    for (final batch in batches) {
      final siembraDay = _dayOnly(batch.fechaSiembra);
      if (siembraDay.isAfter(end)) {
        // El lote fue sembrado después del cierre de este semestre
        continue;
      }

      final batchMorts = mortalities.where((m) => m.loteId == batch.id).toList();
      final outTransfers = transfers.where((t) => t.loteOrigenId == batch.id).toList();
      final inTransfers = transfers.where((t) => t.loteDestinoId == batch.id).toList();
      final batchSales = activeSales.where((s) => s.loteId == batch.id).toList();

      final isDividedChild = batch.lotePadreId != null && batch.lotePadreId!.trim().isNotEmpty;

      int poblacionInicial = 0;
      int siembras = 0;
      int trasladosEntrantes = 0;

      if (siembraDay.isBefore(start)) {
        final mortPre = batchMorts
            .where((m) => _dayOnly(m.fecha).isBefore(start))
            .fold<int>(0, (sum, m) => sum + m.cantidadPecesMuertos);
        final outPre = outTransfers
            .where((t) => _dayOnly(t.fechaOperacion).isBefore(start))
            .fold<int>(0, (sum, t) => sum + t.pecesTrasladados);
        final inExtraPre = inTransfers
            .where((t) => _dayOnly(t.fechaOperacion).isBefore(start) && _dayOnly(t.fechaOperacion).isAfter(siembraDay))
            .fold<int>(0, (sum, t) => sum + t.pecesTrasladados);
        final salesPre = batchSales
            .where((s) => _dayOnly(s.creadoEn).isBefore(start))
            .fold<int>(0, (sum, s) => sum + _resolveSaleFishCount(s, batch));

        poblacionInicial = batch.cantidadInicialPeces + inExtraPre - mortPre - outPre - salesPre;
        trasladosEntrantes = inTransfers
            .where((t) => _inRange(_dayOnly(t.fechaOperacion), start, end) && _dayOnly(t.fechaOperacion).isAfter(siembraDay))
            .fold<int>(0, (sum, t) => sum + t.pecesTrasladados);
      } else {
        // Creado dentro del semestre [start, end]
        if (isDividedChild) {
          trasladosEntrantes = batch.cantidadInicialPeces +
              inTransfers
                  .where((t) => _inRange(_dayOnly(t.fechaOperacion), start, end) && _dayOnly(t.fechaOperacion).isAfter(siembraDay))
                  .fold<int>(0, (sum, t) => sum + t.pecesTrasladados);
        } else {
          siembras = batch.cantidadInicialPeces;
          trasladosEntrantes = inTransfers
              .where((t) => _inRange(_dayOnly(t.fechaOperacion), start, end) && _dayOnly(t.fechaOperacion).isAfter(siembraDay))
              .fold<int>(0, (sum, t) => sum + t.pecesTrasladados);
        }
      }

      final mortalidadSem = batchMorts
          .where((m) => _inRange(_dayOnly(m.fecha), start, end))
          .fold<int>(0, (sum, m) => sum + m.cantidadPecesMuertos);

      final salidasSem = outTransfers
          .where((t) => _inRange(_dayOnly(t.fechaOperacion), start, end))
          .fold<int>(0, (sum, t) => sum + t.pecesTrasladados);

      final salesInSem = batchSales.where((s) => _inRange(_dayOnly(s.creadoEn), start, end)).toList();
      final cosechasPecesSem = salesInSem.fold<int>(0, (sum, s) => sum + _resolveSaleFishCount(s, batch));
      final cosechasKgSem = salesInSem.fold<double>(0.0, (sum, s) => sum + s.effectivePesoVivoKg);

      final sinActividadEnSemestre = poblacionInicial <= 0 &&
          siembras == 0 &&
          trasladosEntrantes == 0 &&
          mortalidadSem == 0 &&
          salidasSem == 0 &&
          cosechasPecesSem == 0;

      if (sinActividadEnSemestre) {
        continue;
      }

      final pobInicialClamped = poblacionInicial > 0 ? poblacionInicial : 0;
      final pobFinalCalc = pobInicialClamped +
          siembras +
          trasladosEntrantes -
          mortalidadSem -
          salidasSem -
          cosechasPecesSem;

      // Movimientos posteriores al cierre del semestre para validar cuadre frente al stock actual del lote
      final mortPost = batchMorts
          .where((m) => _dayOnly(m.fecha).isAfter(end))
          .fold<int>(0, (sum, m) => sum + m.cantidadPecesMuertos);
      final outPost = outTransfers
          .where((t) => _dayOnly(t.fechaOperacion).isAfter(end))
          .fold<int>(0, (sum, t) => sum + t.pecesTrasladados);
      final inPost = inTransfers
          .where((t) => _dayOnly(t.fechaOperacion).isAfter(end))
          .fold<int>(0, (sum, t) => sum + t.pecesTrasladados);
      final salesPost = batchSales
          .where((s) => _dayOnly(s.creadoEn).isAfter(end))
          .fold<int>(0, (sum, s) => sum + _resolveSaleFishCount(s, batch));

      final proyectadoHoy = pobFinalCalc + inPost - mortPost - outPost - salesPost;
      final diferenciaAuditoria = batch.cantidadActualPeces - proyectadoHoy;

      final pond = pondMap[batch.estanqueId];
      final pondLabel = pond != null
          ? '${pond.sigla.isNotEmpty ? "${pond.sigla} • " : ""}${pond.nombre}'
          : batch.estanqueId;
      final volM3 = pond?.capacidadM3 ?? 0.0;

      final pobFinalPositiva = pobFinalCalc > 0 ? pobFinalCalc : 0;
      final hayMovimientosPost = mortPost > 0 || outPost > 0 || inPost > 0 || salesPost > 0;
      final double biomasaFinalKg = (!hayMovimientosPost &&
              pobFinalPositiva == batch.cantidadActualPeces &&
              batch.biomasaActualKg > 0)
          ? batch.biomasaActualKg
          : (pobFinalPositiva * batch.pesoActualGramos) / 1000.0;

      final densidad = volM3 > 0 ? (biomasaFinalKg / volM3) : 0.0;

      final baseExpuestaNet = pobInicialClamped + siembras + trasladosEntrantes - salidasSem;
      final baseExpuesta = baseExpuestaNet > 0
          ? baseExpuestaNet
          : (pobInicialClamped + siembras + trasladosEntrantes);
      final supervivencia = baseExpuesta > 0
          ? ((1.0 - (mortalidadSem / baseExpuesta)) * 100.0).clamp(0.0, 100.0)
          : 100.0;

      batchBalances.add(
        BatchSemesterBalance(
          loteId: batch.id,
          codigoLote: batch.codigoLote,
          estanqueId: batch.estanqueId,
          estanqueNombre: pondLabel,
          especie: batch.especie,
          volumenEstanqueM3: volM3,
          pesoPromedioGramos: batch.pesoActualGramos,
          poblacionInicial: pobInicialClamped,
          siembras: siembras,
          trasladosEntrantes: trasladosEntrantes,
          mortalidad: mortalidadSem,
          trasladosSalientes: salidasSem,
          cosechasPeces: cosechasPecesSem,
          cosechasBiomasaKg: cosechasKgSem,
          poblacionFinalCalculada: pobFinalCalc,
          diferenciaAuditoriaPeces: diferenciaAuditoria,
          biomasaFinalKg: biomasaFinalKg,
          densidadKgM3: densidad,
          supervivenciaPct: supervivencia,
        ),
      );
    }

    int totalInicial = 0;
    int totalSiembras = 0;
    int totalEntrantes = 0;
    int totalMortalidad = 0;
    int totalSalientes = 0;
    int totalCosechasPeces = 0;
    double totalCosechasKg = 0.0;
    int totalFinal = 0;
    double totalBiomasa = 0.0;

    final usedPondIds = <String>{};
    for (final item in batchBalances) {
      totalInicial += item.poblacionInicial;
      totalSiembras += item.siembras;
      totalEntrantes += item.trasladosEntrantes;
      totalMortalidad += item.mortalidad;
      totalSalientes += item.trasladosSalientes;
      totalCosechasPeces += item.cosechasPeces;
      totalCosechasKg += item.cosechasBiomasaKg;
      totalFinal += item.poblacionFinal;
      totalBiomasa += item.biomasaFinalKg;
      usedPondIds.add(item.estanqueId);
    }

    double volumenTotal = 0.0;
    if (ponds.isNotEmpty) {
      for (final p in ponds.where((p) => !p.isDeleted)) {
        if (usedPondIds.isEmpty || usedPondIds.contains(p.id) || p.estado == PondStatus.active) {
          volumenTotal += p.capacidadM3;
        }
      }
      if (volumenTotal <= 0) {
        volumenTotal = ponds.where((p) => !p.isDeleted).fold(0.0, (s, p) => s + p.capacidadM3);
      }
    }

    final densidadGlobal = volumenTotal > 0 ? (totalBiomasa / volumenTotal) : 0.0;
    final expuestosGlobalNet = totalInicial + totalSiembras + totalEntrantes - totalSalientes;
    final expuestosGlobal = expuestosGlobalNet > 0
        ? expuestosGlobalNet
        : (totalInicial + totalSiembras + totalEntrantes);
    final supervivenciaGlobal = expuestosGlobal > 0
        ? ((1.0 - (totalMortalidad / expuestosGlobal)) * 100.0).clamp(0.0, 100.0)
        : 100.0;

    return SemesterBiologicalSummary(
      semestre: normalizedSem,
      anio: anio,
      fechaInicio: start,
      fechaFin: end,
      lotes: batchBalances,
      poblacionInicialTotal: totalInicial,
      siembrasTotales: totalSiembras,
      trasladosEntrantesTotales: totalEntrantes,
      mortalidadTotal: totalMortalidad,
      trasladosSalientesTotales: totalSalientes,
      cosechasTotalesPeces: totalCosechasPeces,
      cosechasTotalesKg: totalCosechasKg,
      poblacionFinalTotal: totalFinal,
      biomasaFinalTotalKg: totalBiomasa,
      volumenProductivoTotalM3: volumenTotal,
      densidadPromedioKgM3: densidadGlobal,
      supervivenciaGlobalPct: supervivenciaGlobal,
    );
  }
}
