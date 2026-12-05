import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:fishbit_finance/core/events/app_event_bus.dart';
import 'package:fishbit_finance/core/network/supabase_client_provider.dart';
import 'package:fishbit_finance/modules/auth_tenant/presentation/providers/auth_provider.dart';
import 'package:fishbit_finance/modules/finance_payroll/presentation/providers/finance_provider.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/fish_batch.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/pond.dart';
import 'package:fishbit_finance/modules/ponds_batches/presentation/providers/ponds_provider.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/batch_sale.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/client.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/repositories/sales_repository.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/services/harvest_sale_calculator.dart';
import 'package:fishbit_finance/modules/sales_harvest/infrastructure/repositories/supabase_sales_repository.dart';

final salesRepositoryProvider = Provider<SalesRepository>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  final eventBus = ref.watch(eventBusProvider);
  return SupabaseSalesRepository(supabase, eventBus);
});

/// Par inmutable de Lote + Estanque cosechado que aún no cuenta con acta de cierre en Finanzas.
@immutable
class PendingBatchLiquidationItem {
  final FishBatch batch;
  final Pond pond;
  final List<BatchSale> sales;
  final double totalVivoKg;
  final double totalIngresosCop;

  const PendingBatchLiquidationItem({
    required this.batch,
    required this.pond,
    required this.sales,
    required this.totalVivoKg,
    required this.totalIngresosCop,
  });
}

class SalesState {
  final bool isLoading;
  final List<BatchSale> sales;
  final List<Client> clients;
  final String? errorMessage;

  const SalesState({
    this.isLoading = false,
    this.sales = const [],
    this.clients = const [],
    this.errorMessage,
  });

  /// Ventas vigentes (excluye despachos anulados)
  List<BatchSale> get activeSales =>
      sales.where((s) => !s.anulada).toList(growable: false);

  SalesMetricsSummary get summary => SalesMetricsSummary.fromSales(sales);

  double get totalIngresosBrutos => summary.totalIngresosBrutos;
  double get totalRecaudadoCOP => summary.totalRecaudadoCop;
  double get totalPorCobrarCOP => summary.totalPorCobrarCop;
  int get despachosPorCobrarCount => summary.despachosPorCobrarCount;
  double get totalCogs => summary.totalCogs;
  double get totalUtilidadNeta => summary.totalUtilidadNeta;
  double get totalBiomasaVendidaKg => summary.totalBiomasaVivaKg;
  double get totalPesoArregladoKg => summary.totalPesoArregladoKg;
  double get totalMermaKg => summary.totalMermaKg;
  int get totalPecesVendidos => summary.totalPecesVendidos;
  double get margenNetoPromedioPct => summary.margenNetoPromedioPct;
  double get mermaPromedioPct => summary.mermaPromedioPct;
  double get ticketPromedioCOP => summary.ticketPromedioCop;

  SalesState copyWith({
    bool? isLoading,
    List<BatchSale>? sales,
    List<Client>? clients,
    String? errorMessage,
  }) {
    return SalesState(
      isLoading: isLoading ?? this.isLoading,
      sales: sales ?? this.sales,
      clients: clients ?? this.clients,
      errorMessage: errorMessage,
    );
  }
}

class SalesNotifier extends StateNotifier<SalesState> {
  final SalesRepository _repository;
  final Ref _ref;

  SalesNotifier(this._repository, this._ref)
      : super(const SalesState(isLoading: true)) {
    loadSalesData();
    _ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev?.currentUser?.id != next.currentUser?.id ||
          prev?.currentCompany?.id != next.currentCompany?.id ||
          prev?.activeUnitId != next.activeUnitId ||
          (prev?.currentUser == null && next.currentUser != null)) {
        loadSalesData();
      }
    });
  }

  Future<void> loadSalesData() async {
    final auth = _ref.read(authProvider);
    final user = auth.currentUser;
    final unitId =
        auth.activeUnitId ?? user?.unidadAcuicolaId ?? user?.empresaId;
    final empresaId = auth.currentCompany?.id ?? user?.empresaId ?? unitId;

    if (empresaId == null || empresaId.isEmpty) {
      state = state.copyWith(isLoading: false);
      return;
    }

    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final results = await Future.wait([
        _repository.fetchSales(empresaId, unitId ?? empresaId),
        _repository.fetchClients(empresaId),
      ]);
      state = state.copyWith(
        isLoading: false,
        sales: results[0] as List<BatchSale>,
        clients: results[1] as List<Client>,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  Future<bool> recordSale(BatchSale sale) async {
    state = state.copyWith(errorMessage: null);
    try {
      final created = await _repository.recordSale(sale);
      state = state.copyWith(sales: [created, ...state.sales]);
      return true;
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
      return false;
    }
  }

  Future<void> registerSale(BatchSale sale) async {
    await recordSale(sale);
  }

  Future<bool> markSaleAsPaid(
    BatchSale sale, {
    String metodoPago = 'Transferencia',
  }) async {
    state = state.copyWith(errorMessage: null);
    try {
      final updated = await _repository.markSaleAsPaid(
        sale,
        metodoPago: metodoPago,
      );
      final updatedList =
          state.sales.map((s) => s.id == sale.id ? updated : s).toList();
      state = state.copyWith(sales: updatedList);
      return true;
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> cancelSale(
    BatchSale sale, {
    required String motivo,
  }) async {
    state = state.copyWith(errorMessage: null);
    try {
      final cancelled = await _repository.cancelSale(sale, motivo: motivo);
      final updatedList =
          state.sales.map((s) => s.id == sale.id ? cancelled : s).toList();
      state = state.copyWith(sales: updatedList);
      return true;
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
      return false;
    }
  }

  Future<Client?> addClient(Client client) async {
    try {
      final created = await _repository.createClient(client);
      state = state.copyWith(clients: [...state.clients, created]);
      return created;
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
      return null;
    }
  }

  /// Resuelve o crea un comprador antes de registrar la venta para garantizar vínculo `clienteId` (SAL-02).
  Future<Client?> resolveOrCreateBuyer({
    required String empresaId,
    String? selectedClientId,
    required String nombre,
    String? cedulaNit,
    String? telefono,
    bool isWalkInCustomer = false,
  }) async {
    if (isWalkInCustomer) return null;

    if (selectedClientId != null && selectedClientId.isNotEmpty) {
      final found =
          state.clients.where((c) => c.id == selectedClientId).firstOrNull;
      if (found != null) return found;
    }

    final cleanNit = cedulaNit?.trim().toLowerCase() ?? '';
    final cleanName = nombre.trim().toLowerCase();

    final duplicate = state.clients.where((c) {
      if (cleanNit.isNotEmpty &&
          (c.cedulaNit?.trim().toLowerCase() ?? '') == cleanNit) {
        return true;
      }
      return c.nombre.trim().toLowerCase() == cleanName;
    }).firstOrNull;

    if (duplicate != null) return duplicate;

    final draft = Client(
      id: const Uuid().v4(),
      empresaId: empresaId,
      nombre: nombre.trim(),
      cedulaNit: cedulaNit?.trim(),
      telefono: telefono?.trim(),
      creadoEn: DateTime.now(),
    );

    return addClient(draft);
  }
}

final salesProvider = StateNotifierProvider<SalesNotifier, SalesState>((ref) {
  final repo = ref.watch(salesRepositoryProvider);
  return SalesNotifier(repo, ref);
});

/// Directorio comercial memoizado para la pestaña de Compradores (Mini-CRM)
final clientCommercialSummariesProvider =
    Provider.autoDispose<List<ClientCommercialSummary>>((ref) {
  final clients = ref.watch(salesProvider.select((s) => s.clients));
  final sales = ref.watch(salesProvider.select((s) => s.sales));
  return HarvestSaleCalculator.buildClientSummaries(
    clients: clients,
    sales: sales,
  );
});

/// Lotes cosechados con ventas registradas en FishSales que aún están pendientes de liquidar en Finanzas
final pendingBatchLiquidationsProvider =
    Provider.autoDispose<List<PendingBatchLiquidationItem>>((ref) {
  final ponds = ref.watch(pondsProvider.select((s) => s.ponds));
  final batches = ref.watch(pondsProvider.select((s) => s.batches));
  final sales = ref.watch(salesProvider.select((s) => s.sales));
  final liquidations = ref.watch(financeProvider.select((s) => s.liquidations));

  final activeSales = sales.where((s) => !s.anulada).toList();
  if (activeSales.isEmpty || ponds.isEmpty) return const [];

  final liquidatedBatchIds = liquidations
      .map((l) => l.loteId)
      .whereType<String>()
      .where((id) => id.isNotEmpty)
      .toSet();
  final pondById = {for (final p in ponds) p.id: p};

  final items = <PendingBatchLiquidationItem>[];
  for (final batch in batches) {
    if (liquidatedBatchIds.contains(batch.id)) continue;

    final batchSales =
        activeSales.where((s) => s.loteId == batch.id).toList();
    if (batchSales.isEmpty) continue;

    final isReadyToClose = batch.estado == BatchStatus.harvested ||
        batchSales.any((s) => s.esCosechaTotal);
    if (!isReadyToClose) continue;

    final pond = pondById[batch.estanqueId];
    if (pond == null || pond.isDeleted) continue;

    final totalVivo =
        batchSales.fold<double>(0.0, (acc, s) => acc + s.effectivePesoVivoKg);
    final totalIngresos =
        batchSales.fold<double>(0.0, (acc, s) => acc + s.ingresoBruto);

    items.add(
      PendingBatchLiquidationItem(
        batch: batch,
        pond: pond,
        sales: batchSales,
        totalVivoKg: totalVivo,
        totalIngresosCop: totalIngresos,
      ),
    );
  }

  return items;
});
