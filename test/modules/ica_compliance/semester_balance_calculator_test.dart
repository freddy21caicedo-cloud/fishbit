import 'package:flutter_test/flutter_test.dart';
import 'package:fishbit_finance/modules/ica_compliance/domain/services/semester_balance_calculator.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/fish_batch.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/mortality_record.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/pond.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/transfer_record.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/batch_sale.dart';

void main() {
  group('SemesterBalanceCalculator Biological Balance Tests', () {
    final pond1 = Pond(
      id: 'p1',
      empresaId: 'emp1',
      unidadAcuicolaId: 'u1',
      nombre: 'Estanque 1',
      sigla: 'E1',
      capacidadM3: 100.0,
      estado: PondStatus.active,
      creadoEn: DateTime(2026, 1, 1),
    );

    final pond2 = Pond(
      id: 'p2',
      empresaId: 'emp1',
      unidadAcuicolaId: 'u1',
      nombre: 'Estanque 2',
      sigla: 'E2',
      capacidadM3: 100.0,
      estado: PondStatus.active,
      creadoEn: DateTime(2026, 1, 1),
    );

    test('Calculates exact opening population from Semester I and filters Semester II movements by real dates', () {
      // Lote sembrado en Semestre I (Mayo 2026) con 10.000 peces:
      // - En Semestre I murieron 200 -> cierra Semestre I con 9.800 (Pob. Inicial Semestre II = 9.800)
      // - En Semestre II:
      //   * Mortalidad: 300
      //   * Desdoble saliente a lote hijo: 2.000
      //   * Cosecha parcial: 1.500
      //   * Población final esperada lote padre = 9.800 - 300 - 2.000 - 1.500 = 6.000
      final parentBatch = FishBatch(
        id: 'b-parent',
        empresaId: 'emp1',
        unidadAcuicolaId: 'u1',
        estanqueId: 'p1',
        codigoLote: 'L-2026-01',
        especie: 'Tilapia Roja',
        cantidadInicialPeces: 10000,
        cantidadActualPeces: 6000,
        mortalidadAcumuladaPeces: 500,
        pecesTrasladadosSalientes: 2000,
        pecesCosechados: 1500,
        pesoActualGramos: 400.0,
        biomasaActualKg: 2400.0,
        fechaSiembra: DateTime(2026, 5, 10),
        creadoEn: DateTime(2026, 5, 10),
      );

      // Lote hijo creado por desdoble en Agosto 2026 (Semestre II) con 2.000 peces
      // - Mortalidad Semestre II: 50 -> Población final = 1.950
      final childBatch = FishBatch(
        id: 'b-child',
        empresaId: 'emp1',
        unidadAcuicolaId: 'u1',
        estanqueId: 'p2',
        lotePadreId: 'b-parent',
        codigoLote: 'L-2026-01-D1',
        especie: 'Tilapia Roja',
        cantidadInicialPeces: 2000,
        cantidadActualPeces: 1950,
        mortalidadAcumuladaPeces: 50,
        pesoActualGramos: 350.0,
        biomasaActualKg: 682.5,
        fechaSiembra: DateTime(2026, 8, 5),
        creadoEn: DateTime(2026, 8, 5),
      );

      final mortalities = [
        MortalityRecord(
          id: 'm1',
          empresaId: 'emp1',
          unidadAcuicolaId: 'u1',
          estanqueId: 'p1',
          loteId: 'b-parent',
          cantidadPecesMuertos: 200,
          pesoPromedioGramos: 50,
          biomasaPerdidaKg: 10,
          causaProbable: 'Adaptación',
          fecha: DateTime(2026, 6, 15), // Semestre I
          creadoEn: DateTime(2026, 6, 15),
        ),
        MortalityRecord(
          id: 'm2',
          empresaId: 'emp1',
          unidadAcuicolaId: 'u1',
          estanqueId: 'p1',
          loteId: 'b-parent',
          cantidadPecesMuertos: 300,
          pesoPromedioGramos: 250,
          biomasaPerdidaKg: 75,
          causaProbable: 'Manejo',
          fecha: DateTime(2026, 9, 12), // Semestre II
          creadoEn: DateTime(2026, 9, 12),
        ),
        MortalityRecord(
          id: 'm3',
          empresaId: 'emp1',
          unidadAcuicolaId: 'u1',
          estanqueId: 'p2',
          loteId: 'b-child',
          cantidadPecesMuertos: 50,
          pesoPromedioGramos: 300,
          biomasaPerdidaKg: 15,
          causaProbable: 'Post-traslado',
          fecha: DateTime(2026, 8, 10), // Semestre II
          creadoEn: DateTime(2026, 8, 10),
        ),
      ];

      final transfers = [
        TransferRecord(
          id: 't1',
          empresaId: 'emp1',
          unidadAcuicolaId: 'u1',
          loteOrigenId: 'b-parent',
          loteDestinoId: 'b-child',
          estanqueOrigenId: 'p1',
          estanqueDestinoId: 'p2',
          tipoOperacion: TransferType.desdobleParcial,
          pecesTrasladados: 2000,
          pesoPromedioGramos: 200,
          biomasaTrasladadaKg: 400,
          proporcionCostos: 0.2,
          fechaOperacion: DateTime(2026, 8, 5), // Semestre II
          creadoEn: DateTime(2026, 8, 5),
        ),
      ];

      final sales = [
        BatchSale(
          id: 's1',
          empresaId: 'emp1',
          unidadAcuicolaId: 'u1',
          estanqueId: 'p1',
          clienteNombre: 'Comercializadora del Sur',
          loteId: 'b-parent',
          codigoLote: 'L-2026-01',
          estanqueNombre: 'Estanque 1',
          especie: 'Tilapia Roja',
          cantidadPeces: 1500,
          biomasaVendidaKg: 600.0,
          precioUnitarioKg: 11000,
          ingresoBruto: 6600000,
          cogs: 4200000,
          utilidadNeta: 2400000,
          creadoEn: DateTime(2026, 11, 20), // Semestre II
        ),
      ];

      // Verificar Semestre I (Ene - Jun 2026)
      final sem1 = SemesterBalanceCalculator.calculate(
        semestre: 1,
        anio: 2026,
        ponds: [pond1, pond2],
        batches: [parentBatch, childBatch],
        mortalities: mortalities,
        transfers: transfers,
        sales: sales,
      );

      expect(sem1.lotes.length, 1); // childBatch aún no existía en Semestre I
      expect(sem1.poblacionInicialTotal, 0);
      expect(sem1.siembrasTotales, 10000);
      expect(sem1.mortalidadTotal, 200);
      expect(sem1.poblacionFinalTotal, 9800);
      expect(sem1.lotesConDescuadre, 0);

      // Verificar Semestre II (Jul - Dic 2026)
      final sem2 = SemesterBalanceCalculator.calculate(
        semestre: 2,
        anio: 2026,
        ponds: [pond1, pond2],
        batches: [parentBatch, childBatch],
        mortalities: mortalities,
        transfers: transfers,
        sales: sales,
      );

      expect(sem2.lotes.length, 2);
      expect(sem2.poblacionInicialTotal, 9800);
      expect(sem2.siembrasTotales, 0); // El lote hijo entra como traslado, no doble siembra
      expect(sem2.trasladosEntrantesTotales, 2000);
      expect(sem2.trasladosSalientesTotales, 2000);
      expect(sem2.mortalidadTotal, 350);
      expect(sem2.cosechasTotalesPeces, 1500);
      expect(sem2.poblacionFinalTotal, 7950); // 6.000 + 1.950
      expect(sem2.biomasaFinalTotalKg, closeTo(3082.5, 0.01));
      expect(sem2.densidadPromedioKgM3, closeTo(3082.5 / 200.0, 0.01));
      expect(sem2.lotesConDescuadre, 0);
    });
  });
}
