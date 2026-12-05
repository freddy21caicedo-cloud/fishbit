import 'package:flutter_test/flutter_test.dart';
import 'package:fishbit_finance/modules/finance_payroll/domain/models/jornal_record.dart';
import 'package:fishbit_finance/modules/finance_payroll/domain/models/pond_liquidation_report.dart';
import 'package:fishbit_finance/modules/finance_payroll/domain/services/pond_liquidation_engine.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/fish_batch.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/pond.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/batch_sale.dart';
import 'package:fishbit_finance/modules/water_quality/domain/models/water_parameter.dart';

void main() {
  group('PondLiquidationEngine Tests', () {
    final basePond = Pond(
      id: 'p-8',
      empresaId: 'emp-1',
      unidadAcuicolaId: 'u-1',
      nombre: 'Estanque 8',
      sigla: 'E8',
      capacidadM3: 120.0,
      biomasaKg: 5400.0,
      costoAcumuladoBiologico: 18000000.0,
      especieActual: 'Tilapia Roja',
      estado: PondStatus.active,
      creadoEn: DateTime(2026, 1, 1),
    );

    final baseBatch = FishBatch(
      id: 'b-8',
      empresaId: 'emp-1',
      unidadAcuicolaId: 'u-1',
      estanqueId: 'p-8',
      codigoLote: 'LOT-E8',
      especie: 'Tilapia Roja',
      cantidadInicialPeces: 10000,
      cantidadActualPeces: 9500,
      mortalidadAcumuladaPeces: 500, // Esperados vivos = 9.500
      pesoInicialGramos: 5.0,
      pesoActualGramos: 600.0,
      biomasaInicialKg: 50.0,
      biomasaActualKg: 5700.0,
      alimentoAcumuladoKg: 7500.0,
      costoInicialAlevinos: 2000000.0, // $200 por alevino
      costoAcumuladoInsumos: 22500000.0, // $3.000 por Kg de alimento
      fechaSiembra: DateTime.now().subtract(const Duration(days: 120)),
      estado: BatchStatus.active,
      creadoEn: DateTime(2026, 1, 1),
    );

    test('Calcula población probable, mortalidad oculta triple y recomienda monitoreo de agua si es insuficiente', () {
      // Se venden 5.100 Kg a 600 g promedio => Población probable = 8.500 peces
      // Esperados = 9.500 => Mortalidad oculta = 1.000 peces (10%)
      final report = PondLiquidationEngine.evaluate(
        pond: basePond,
        batch: baseBatch,
        biomasaRealVendidaKg: 5100.0,
        pesoPromedioFinalG: 600.0,
        precioVentaKg: 11000.0,
        totalBiomasaGranjaKg: 5400.0,
        totalNominaFijaGranja: 1500000.0,
        jornalesGranja: const [],
        totalEnergiaGranja: 400000.0,
        totalDepreciacionCapexMes: 200000.0,
        waterParameters: const [], // Sin análisis de agua
        fcaObjetivo: 1.25,
        pesoMetaCosechaG: 600.0,
      );

      expect(report.poblacionProbableFinal, 8500);
      expect(report.poblacionEsperadaViva, 9500);
      expect(report.mortalidadOcultaPeces, 1000);
      expect(report.mortalidadOcultaPct, closeTo(10.0, 0.01));

      // Alevino perdido = 1.000 * $200 = $200.000
      expect(report.perdidaAlevinoCop, closeTo(200000.0, 0.1));
      // Biomasa no cosechada = 1.000 * 0.6 Kg = 600 Kg => Venta no percibida = $6.600.000
      expect(report.biomasaNoCosechadaKg, closeTo(600.0, 0.01));
      expect(report.ventaNoPercibidaCop, closeTo(6600000.0, 1.0));
      // Alimento perdido > 0
      expect(report.alimentoPerdidoKg, greaterThan(0.0));
      expect(report.perdidaAlimentoCop, greaterThan(0.0));

      // FCA real = 7500 / (5100 - 50) = 1.485
      expect(report.fcaReal, closeTo(1.485, 0.01));
      expect(report.waterCoverageStatus, WaterCoverageStatus.insufficient);
      expect(report.waterRecommendationMessage, contains('eslabones'));

      // Resalta fortalezas reales (talla comercial lograda, mano de obra controlada, rentabilidad)
      expect(report.fortalezasPositivas, isNotEmpty);
      expect(
        report.fortalezasPositivas.any((f) => f.contains('600 g/pez')),
        isTrue,
      );
    });

    test('Detecta alerta de exceso de mano de obra (>18%) y eventos críticos de oxígeno en agua', () {
      final waterReadings = List.generate(
        10,
        (i) => WaterParameter(
          id: 'w-$i',
          empresaId: 'emp-1',
          unidadAcuicolaId: 'u-1',
          estanqueId: 'p-8',
          fecha: DateTime.now().subtract(Duration(days: i * 5)),
          oxigenoMgL: i < 3 ? 2.8 : 5.8, // 3 eventos críticos de hipoxia
          ph: 7.4,
        ),
      );

      final heavyJornal = JornalRecord(
        id: 'j-heavy',
        empresaId: 'emp-1',
        unidadAcuicolaId: 'u-1',
        estanqueId: 'p-8',
        laborRealizada: 'Manejo intensivo manual',
        cantidadJornales: 100,
        valorPorJornal: 80000,
        totalPagado: 8000000, // $8M directos en mano de obra
        fecha: DateTime.now(),
        creadoEn: DateTime.now(),
      );

      final report = PondLiquidationEngine.evaluate(
        pond: basePond,
        batch: baseBatch,
        biomasaRealVendidaKg: 5400.0,
        pesoPromedioFinalG: 600.0,
        precioVentaKg: 11000.0,
        totalBiomasaGranjaKg: 5400.0,
        totalNominaFijaGranja: 2000000.0,
        jornalesGranja: [heavyJornal],
        totalEnergiaGranja: 200000.0,
        totalDepreciacionCapexMes: 100000.0,
        waterParameters: waterReadings,
        fcaObjetivo: 1.25,
      );

      expect(report.waterCoverageStatus, WaterCoverageStatus.withAlerts);
      expect(report.criticalOxygenEvents, 3);
      expect(report.hasHighLaborAlert, isTrue);
      expect(report.pctManoObra, greaterThan(18.0));
      expect(report.laborDiagnosticMessage, contains('Evalúa optimizar'));
    });

    test('PondLiquidationRecord serializa y deserializa correctamente para Supabase', () {
      final rec = PondLiquidationRecord(
        id: 'liq-1',
        empresaId: 'emp-1',
        unidadAcuicolaId: 'u-1',
        estanqueId: 'p-8',
        loteId: 'b-8',
        estanqueNombre: 'Estanque 8',
        especie: 'Tilapia Roja',
        biomasaRealVendidaKg: 5100,
        pesoPromedioFinalG: 600,
        precioVentaKg: 11000,
        poblacionEsperada: 9500,
        poblacionProbableFinal: 8500,
        mortalidadOcultaPeces: 1000,
        perdidaAlevinoCop: 200000,
        perdidaAlimentoCop: 1125000,
        ventaNoPercibidaCop: 6600000,
        fcaReal: 1.48,
        cpkRealFinal: 5200,
        costoTotalEstanque: 26520000,
        ingresoRealVenta: 56100000,
        utilidadReal: 29580000,
        scoreEstabilidad: 82,
        observaciones: 'Ciclo cerrado con buen margen',
        creadoEn: DateTime(2026, 12, 1),
      );

      final json = rec.toJson();
      final parsed = PondLiquidationRecord.fromJson(json);
      expect(parsed.estanqueNombre, 'Estanque 8');
      expect(parsed.mortalidadOcultaPeces, 1000);
      expect(parsed.scoreEstabilidad, 82);
      expect(parsed.observaciones, 'Ciclo cerrado con buen margen');
    });

    test('Concilia múltiples despachos de FishSales (mermas y conteo real) y prorratea OPEX justo en estanque ya cosechado', () {
      // Estanque ya cosechado (biomasaKg == 0) mientras otros estanques de la granja suman 5.000 Kg activos
      final harvestedPond = basePond.copyWith(
        biomasaKg: 0.0,
        estado: PondStatus.available,
      );
      final harvestedBatch = baseBatch.copyWith(
        biomasaActualKg: 0.0,
        cantidadActualPeces: 0,
        estado: BatchStatus.harvested,
      );

      final sale1 = BatchSale(
        id: 's-1',
        empresaId: 'emp-1',
        unidadAcuicolaId: 'u-1',
        estanqueId: 'p-8',
        clienteNombre: 'Mayorista Norte',
        loteId: 'b-8',
        codigoLote: 'LOT-E8',
        estanqueNombre: 'Estanque 8',
        especie: 'Tilapia Roja',
        tipoVenta: SalePresentation.evisceradoCompleto,
        cantidadPeces: 4500,
        pesoVivoKg: 2700.0,
        pesoArregladoKg: 2250.0,
        mermaKg: 450.0,
        mermaPct: 16.67,
        baseCobro: 'peso_arreglado',
        biomasaVendidaKg: 2700.0,
        precioUnitarioKg: 13200.0,
        ingresoBruto: 29700000.0,
        cogs: 12000000.0,
        utilidadNeta: 17700000.0,
        creadoEn: DateTime.now().subtract(const Duration(days: 2)),
      );

      final sale2 = BatchSale(
        id: 's-2',
        empresaId: 'emp-1',
        unidadAcuicolaId: 'u-1',
        estanqueId: 'p-8',
        clienteNombre: 'Plaza Central',
        loteId: 'b-8',
        codigoLote: 'LOT-E8',
        estanqueNombre: 'Estanque 8',
        especie: 'Tilapia Roja',
        tipoVenta: SalePresentation.vivo,
        cantidadPeces: 4500,
        pesoVivoKg: 2300.0,
        pesoArregladoKg: 2300.0,
        mermaKg: 0.0,
        mermaPct: 0.0,
        baseCobro: 'peso_vivo',
        biomasaVendidaKg: 2300.0,
        precioUnitarioKg: 10500.0,
        ingresoBruto: 24150000.0,
        cogs: 10500000.0,
        utilidadNeta: 13650000.0,
        esCosechaTotal: true,
        creadoEn: DateTime.now(),
      );

      const totalVivo = 5000.0;
      const totalIngresosExactos = 53850000.0; // 29.700.000 + 24.150.000
      const avgPriceVivo = totalIngresosExactos / totalVivo; // 10.770 COP/Kg

      final report = PondLiquidationEngine.evaluate(
        pond: harvestedPond,
        batch: harvestedBatch,
        biomasaRealVendidaKg: totalVivo,
        pesoPromedioFinalG: 556.0,
        precioVentaKg: avgPriceVivo,
        totalBiomasaGranjaKg: 5000.0, // Otros estanques activos tienen 5.000 Kg
        totalNominaFijaGranja: 2000000.0,
        jornalesGranja: const [],
        totalEnergiaGranja: 600000.0,
        totalDepreciacionCapexMes: 0.0,
        batchSales: [sale1, sale2],
      );

      // Usa conteo exacto de FishSales (4.500 + 4.500 = 9.000 peces reales vs 9.500 esperados => 500 ocultos)
      expect(report.usaConteoRealFishSales, isTrue);
      expect(report.poblacionProbableFinal, 9000);
      expect(report.mortalidadOcultaPeces, 500);
      expect(report.despachosVinculadosCount, 2);
      expect(report.mermaTotalKg, closeTo(450.0, 0.01));
      expect(report.ingresoRealVentaCop, closeTo(totalIngresosExactos, 0.1));

      // Prorrateo justo: 5.000 Kg cosechados / (5.000 Kg otros estanques + 5.000 Kg este lote) = 50% de nómina ($1.000.000), NO el 100%
      expect(report.costoManoObraProrrateada, closeTo(1000000.0, 0.1));
    });
  });
}
