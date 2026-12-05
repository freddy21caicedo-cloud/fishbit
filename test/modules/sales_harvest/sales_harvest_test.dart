import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fishbit_finance/core/design_system/hero_tabs.dart';
import 'package:fishbit_finance/modules/auth_tenant/domain/models/company.dart';
import 'package:fishbit_finance/modules/auth_tenant/domain/models/user_member.dart';
import 'package:fishbit_finance/modules/auth_tenant/presentation/providers/auth_provider.dart';
import 'package:fishbit_finance/modules/finance_payroll/domain/models/energy_bill.dart';
import 'package:fishbit_finance/modules/finance_payroll/domain/models/jornal_record.dart';
import 'package:fishbit_finance/modules/finance_payroll/domain/models/maintenance_record.dart';
import 'package:fishbit_finance/modules/finance_payroll/domain/models/payroll_config.dart';
import 'package:fishbit_finance/modules/finance_payroll/domain/models/payroll_record.dart';
import 'package:fishbit_finance/modules/finance_payroll/domain/models/pond_liquidation_report.dart';
import 'package:fishbit_finance/modules/finance_payroll/domain/repositories/finance_repository.dart';
import 'package:fishbit_finance/modules/finance_payroll/presentation/providers/finance_provider.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/biometria_record.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/fish_batch.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/mortality_record.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/pond.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/transfer_record.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/repositories/ponds_repository.dart';
import 'package:fishbit_finance/modules/ponds_batches/presentation/providers/ponds_provider.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/batch_sale.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/client.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/repositories/sales_repository.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/services/harvest_sale_calculator.dart';
import 'package:fishbit_finance/modules/sales_harvest/presentation/providers/sales_provider.dart';
import 'package:fishbit_finance/modules/sales_harvest/presentation/screens/sales_screen.dart';
import '../../helpers/test_auth_helper.dart';

class FakeSalesRepository implements SalesRepository {
  final List<BatchSale> mockSales;
  final List<Client> mockClients;
  final bool shouldFail;

  FakeSalesRepository({
    this.mockSales = const [],
    this.mockClients = const [],
    this.shouldFail = false,
  });

  @override
  Future<List<BatchSale>> fetchSales(
    String empresaId,
    String unidadAcuicolaId,
  ) async {
    if (shouldFail) throw Exception('Sales DB Outage');
    return List<BatchSale>.from(mockSales);
  }

  @override
  Future<List<Client>> fetchClients(String empresaId) async {
    if (shouldFail) throw Exception('Clients DB Outage');
    return List<Client>.from(mockClients);
  }

  @override
  Future<BatchSale> recordSale(BatchSale sale) async {
    if (shouldFail) throw Exception('Failed to record sale');
    return sale;
  }

  @override
  Future<BatchSale> markSaleAsPaid(
    BatchSale sale, {
    required String metodoPago,
  }) async {
    if (shouldFail) throw Exception('Failed to mark paid');
    return sale.copyWith(
      estadoPago: 'Pagado',
      metodoPago: metodoPago,
      fechaCobro: DateTime.now(),
    );
  }

  @override
  Future<BatchSale> cancelSale(
    BatchSale sale, {
    required String motivo,
  }) async {
    if (shouldFail) throw Exception('Failed to cancel sale');
    return sale.copyWith(
      anulada: true,
      motivoAnulacion: motivo,
      anuladaEn: DateTime.now(),
    );
  }

  @override
  Future<Client> createClient(Client client) async {
    if (shouldFail) throw Exception('Failed to create client');
    return client;
  }
}

class _StubPondsRepo implements PondsRepository {
  final List<Pond> ponds;
  final List<FishBatch> batches;

  _StubPondsRepo({this.ponds = const [], this.batches = const []});

  @override
  Future<List<Pond>> fetchPondsByUnit(String e, String u) async => ponds;
  @override
  Future<List<FishBatch>> fetchBatchesByUnit(String e, String u) async =>
      batches;
  @override
  Future<List<BiometriaRecord>> fetchBiometriesByUnit(
    String e,
    String u, {
    String? pondId,
    String? batchId,
  }) async =>
      const [];
  @override
  Future<List<MortalityRecord>> fetchMortalityByUnit(
    String e,
    String u, {
    String? pondId,
    String? batchId,
  }) async =>
      const [];
  @override
  Future<List<TransferRecord>> fetchTransfersByUnit(
    String e,
    String u, {
    String? pondId,
    String? batchId,
  }) async =>
      const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubFinanceRepo implements FinanceRepository {
  @override
  Future<PayrollConfig> fetchPayrollConfig(String e) async =>
      const PayrollConfig();
  @override
  Future<List<PayrollRecord>> fetchPayroll(String e, String u) async =>
      const [];
  @override
  Future<List<JornalRecord>> fetchJornales(String e, String u) async =>
      const [];
  @override
  Future<List<EnergyBill>> fetchEnergyBills(String e, String u) async =>
      const [];
  @override
  Future<List<MaintenanceRecord>> fetchMaintenances(String e, String u) async =>
      const [];
  @override
  Future<List<PondLiquidationRecord>> fetchPondLiquidations(
    String e,
    String u,
  ) async =>
      const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('BatchSale & HarvestSaleCalculator Domain Tests', () {
    test('Calculates financial metrics, credit status and net margin accurately', () {
      final sale = BatchSale(
        id: 'sale-001',
        empresaId: 'emp-10',
        unidadAcuicolaId: 'unit-10',
        estanqueId: 'pond-1',
        clienteId: 'cli-1',
        clienteNombre: 'Distribuidora del Centro',
        loteId: 'lote-10',
        codigoLote: 'L-2026-TIL-01',
        estanqueNombre: 'Estanque 1',
        especie: 'Tilapia Roja',
        biomasaVendidaKg: 1000.0,
        precioUnitarioKg: 9500.0,
        ingresoBruto: 9500000.0,
        cogs: 6000000.0,
        utilidadNeta: 3500000.0,
        estadoPago: 'Pendiente',
        metodoPago: 'Credito',
        fechaVencimientoPago: DateTime.now().subtract(const Duration(days: 2)),
        pesoPromedioG: 500.0,
        porcentajeViscerasPct: 12.5,
        creadoEn: DateTime(2026, 8, 20),
      );

      expect(sale.margenNetoPct, closeTo(36.84, 0.01));
      expect(sale.isPendienteCobro, isTrue);
      expect(sale.isCreditoVencido, isTrue);

      final json = sale.toJson();
      final parsed = BatchSale.fromJson(json);
      expect(parsed.estanqueId, 'pond-1');
      expect(parsed.metodoPago, 'Credito');
      expect(parsed.isPendienteCobro, isTrue);
    });

    test('Stabilizes direct CPK across sequential partial harvests (raleos) without artificial doubling', () {
      // Lote de 2.000 Kg producidos con costo total directo de $10.000.000 ($5.000 / Kg)
      final initialBatch = FishBatch(
        id: 'b-raleo',
        empresaId: 'emp-1',
        unidadAcuicolaId: 'unit-1',
        estanqueId: 'pond-1',
        codigoLote: 'LOT-RALEO-01',
        especie: 'Tilapia Roja',
        cantidadInicialPeces: 4000,
        cantidadActualPeces: 4000,
        pesoActualGramos: 500.0,
        biomasaActualKg: 2000.0,
        costoInicialAlevinos: 2000000.0,
        costoAcumuladoInsumos: 8000000.0,
        fechaSiembra: DateTime(2026, 6, 1),
        creadoEn: DateTime(2026, 6, 1),
      );

      // 1.er Despesque parcial: 1.000 Kg
      final eval1 = HarvestSaleCalculator.evaluateDraft(
        batch: initialBatch,
        presentation: SalePresentation.vivo,
        cantidadPeces: 2000,
        pesoVivoKg: 1000.0,
        pesoArregladoInputKg: 1000.0,
        baseCobro: 'peso_vivo',
        precioUnitarioKg: 10000.0,
        existingSales: const [],
      );

      expect(eval1.cpkDirectoEstabilizado, closeTo(5000.0, 0.01));
      expect(eval1.cogs, closeTo(5000000.0, 0.1));
      expect(eval1.esCosechaTotal, isFalse);

      final sale1 = BatchSale(
        id: 's-r1',
        empresaId: 'emp-1',
        unidadAcuicolaId: 'unit-1',
        clienteNombre: 'Mayorista 1',
        loteId: 'b-raleo',
        codigoLote: 'LOT-RALEO-01',
        estanqueNombre: 'Estanque 1',
        especie: 'Tilapia Roja',
        cantidadPeces: 2000,
        pesoVivoKg: 1000.0,
        biomasaVendidaKg: 1000.0,
        precioUnitarioKg: 10000.0,
        ingresoBruto: 10000000.0,
        cogs: eval1.cogs,
        utilidadNeta: eval1.utilidadNeta,
        creadoEn: DateTime.now(),
      );

      // Tras el 1.er despesque, quedan 1.000 Kg en el lote
      final batchAfterFirstHarvest = initialBatch.copyWith(
        cantidadActualPeces: 2000,
        biomasaActualKg: 1000.0,
        pecesCosechados: 2000,
      );

      // 2.º Despesque final: los 1.000 Kg restantes
      final eval2 = HarvestSaleCalculator.evaluateDraft(
        batch: batchAfterFirstHarvest,
        presentation: SalePresentation.vivo,
        cantidadPeces: 2000,
        pesoVivoKg: 1000.0,
        pesoArregladoInputKg: 1000.0,
        baseCobro: 'peso_vivo',
        precioUnitarioKg: 10000.0,
        existingSales: [sale1],
      );

      // El CPK se mantiene en $5.000/Kg (no se infla a $10.000/Kg) y suma exacto $10M de COGS total
      expect(eval2.cpkDirectoEstabilizado, closeTo(5000.0, 0.01));
      expect(eval2.cogs, closeTo(5000000.0, 0.1));
      expect(eval1.cogs + eval2.cogs, closeTo(initialBatch.costoTotal, 0.1));
      expect(eval2.esCosechaTotal, isTrue);
    });

    test('Blocks sale submission when batch is under ICA sanitary withdrawal period', () {
      final withdrawalBatch = FishBatch(
        id: 'b-ica',
        empresaId: 'emp-1',
        unidadAcuicolaId: 'unit-1',
        estanqueId: 'pond-1',
        codigoLote: 'LOT-ICA-01',
        especie: 'Tilapia Roja',
        cantidadInicialPeces: 1000,
        cantidadActualPeces: 1000,
        pesoActualGramos: 500.0,
        biomasaActualKg: 500.0,
        diasRetiroSanitarioRestantes: 12,
        fechaSiembra: DateTime(2026, 6, 1),
        creadoEn: DateTime(2026, 6, 1),
      );

      final eval = HarvestSaleCalculator.evaluateDraft(
        batch: withdrawalBatch,
        presentation: SalePresentation.vivo,
        cantidadPeces: 500,
        pesoVivoKg: 250.0,
        pesoArregladoInputKg: 250.0,
        baseCobro: 'peso_vivo',
        precioUnitarioKg: 11000.0,
      );

      expect(eval.bloqueadoPorRetiroIca, isTrue);
      expect(eval.canSubmit, isFalse);
    });

    test('SalesState separates cash collected vs pending portfolio and excludes cancelled sales', () {
      final paidSale = BatchSale(
        id: 's-paid',
        empresaId: 'emp-1',
        unidadAcuicolaId: 'unit-1',
        clienteNombre: 'Cliente Contado',
        loteId: 'l1',
        codigoLote: 'L1',
        estanqueNombre: 'E1',
        especie: 'Tilapia',
        biomasaVendidaKg: 1000.0,
        precioUnitarioKg: 9000.0,
        ingresoBruto: 9000000.0,
        cogs: 6000000.0,
        utilidadNeta: 3000000.0,
        estadoPago: 'Pagado',
        creadoEn: DateTime.now(),
      );

      final creditSale = BatchSale(
        id: 's-credit',
        empresaId: 'emp-1',
        unidadAcuicolaId: 'unit-1',
        clienteNombre: 'Cliente Mayorista',
        loteId: 'l2',
        codigoLote: 'L2',
        estanqueNombre: 'E2',
        especie: 'Cachama',
        biomasaVendidaKg: 500.0,
        precioUnitarioKg: 8000.0,
        ingresoBruto: 4000000.0,
        cogs: 2500000.0,
        utilidadNeta: 1500000.0,
        estadoPago: 'Pendiente',
        metodoPago: 'Credito',
        creadoEn: DateTime.now(),
      );

      final cancelledSale = paidSale.copyWith(id: 's-void', anulada: true);

      final state = SalesState(sales: [paidSale, creditSale, cancelledSale]);
      expect(state.activeSales.length, 2);
      expect(state.totalIngresosBrutos, 13000000.0);
      expect(state.totalRecaudadoCOP, 9000000.0);
      expect(state.totalPorCobrarCOP, 4000000.0);
      expect(state.despachosPorCobrarCount, 1);
    });
  });

  group('SalesScreen UI/UX & Articulation Widget Tests', () {
    testWidgets('Renders FishBit Sales 3 HeroTabs, pending liquidation banner, portfolio collection and CRM in dark & light themes', (tester) async {
      final user = UserMember(
        id: 'u-1',
        email: 'admin@fishbit.co',
        nombre: 'Admin FishBit',
        role: UserRole.admin,
        empresaId: 'emp-1',
        unidadAcuicolaId: 'unit-1',
        creadoEn: DateTime(2026, 1, 1),
      );
      const company = Company(
        id: 'emp-1',
        nombreComercial: 'Piscícola Test',
        razonSocial: 'Piscícola Test S.A.S.',
        nit: '900123456',
      );
      final pond = Pond(
        id: 'p-1',
        empresaId: 'emp-1',
        unidadAcuicolaId: 'unit-1',
        nombre: 'Estanque 1',
        sigla: 'E1',
        capacidadM3: 200,
        estado: PondStatus.available,
        biomasaKg: 0,
        creadoEn: DateTime(2026, 1, 1),
      );
      final harvestedBatch = FishBatch(
        id: 'b-harv-1',
        empresaId: 'emp-1',
        unidadAcuicolaId: 'unit-1',
        estanqueId: 'p-1',
        codigoLote: 'LOT-E1-HARV',
        especie: 'Tilapia Roja',
        cantidadInicialPeces: 2000,
        cantidadActualPeces: 0,
        biomasaActualKg: 0,
        estado: BatchStatus.harvested,
        fechaSiembra: DateTime(2026, 6, 1),
        creadoEn: DateTime(2026, 6, 1),
      );
      final client = Client(
        id: 'cli-1',
        empresaId: 'emp-1',
        nombre: 'Distribuidora Sur',
        cedulaNit: '900.111.222-3',
        creadoEn: DateTime(2026, 6, 1),
      );
      final creditSale = BatchSale(
        id: 's-cred-1',
        empresaId: 'emp-1',
        unidadAcuicolaId: 'unit-1',
        estanqueId: 'p-1',
        clienteId: 'cli-1',
        clienteNombre: 'Distribuidora Sur',
        clienteCedulaNit: '900.111.222-3',
        loteId: 'b-harv-1',
        codigoLote: 'LOT-E1-HARV',
        estanqueNombre: 'Estanque 1',
        especie: 'Tilapia Roja',
        tipoVenta: SalePresentation.evisceradoCompleto,
        cantidadPeces: 1900,
        pesoVivoKg: 950,
        pesoArregladoKg: 800,
        mermaKg: 150,
        mermaPct: 15.8,
        biomasaVendidaKg: 950,
        precioUnitarioKg: 12000,
        ingresoBruto: 9600000,
        cogs: 5200000,
        utilidadNeta: 4400000,
        estadoPago: 'Pendiente',
        metodoPago: 'Credito',
        esCosechaTotal: true,
        creadoEn: DateTime.now(),
      );

      for (final theme in [ThemeData.dark(), ThemeData.light()]) {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(
                (ref) => AuthNotifierMock(
                  AuthState(
                    currentUser: user,
                    currentCompany: company,
                    activeUnitId: 'unit-1',
                  ),
                ),
              ),
              pondsRepositoryProvider.overrideWithValue(
                _StubPondsRepo(ponds: [pond], batches: [harvestedBatch]),
              ),
              financeRepositoryProvider.overrideWithValue(_StubFinanceRepo()),
              salesRepositoryProvider.overrideWithValue(
                FakeSalesRepository(
                  mockSales: [creditSale],
                  mockClients: [client],
                ),
              ),
            ],
            child: MaterialApp(
              theme: theme,
              home: const SalesScreen(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 600));

        expect(find.textContaining('FishBit Sales', findRichText: true), findsOneWidget);
        expect(find.byType(HeroTabsBar), findsOneWidget);
        expect(find.byKey(const Key('sales_pending_liquidation_banner')), findsOneWidget);
        expect(find.byKey(const Key('collect_btn_s-cred-1')), findsOneWidget);

        // Cambiar a Analítica y Mermas
        await tester.tap(find.byKey(const Key('tab_sales_analitica')));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('BALANCE DE BIOMASA Y MERMA DE PROCESO'), findsOneWidget);

        // Cambiar a Compradores (Mini-CRM)
        await tester.tap(find.byKey(const Key('tab_sales_compradores')));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Distribuidora Sur'), findsOneWidget);
        expect(find.byKey(const Key('sell_to_client_cli-1')), findsOneWidget);
      }

      await tester.binding.setSurfaceSize(null);
    });
  });
}
