import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:fishbit_finance/core/design_system/app_colors.dart';
import 'package:fishbit_finance/core/design_system/app_typography.dart';
import 'package:fishbit_finance/core/design_system/fade_content.dart';
import 'package:fishbit_finance/core/design_system/fishbit_header.dart';
import 'package:fishbit_finance/core/design_system/floating_dock_layout.dart';
import 'package:fishbit_finance/core/design_system/glass_badge.dart';
import 'package:fishbit_finance/core/design_system/glass_button.dart';
import 'package:fishbit_finance/core/design_system/glass_container.dart';
import 'package:fishbit_finance/core/design_system/glass_date_picker.dart';
import 'package:fishbit_finance/core/design_system/glass_form_field.dart';
import 'package:fishbit_finance/core/design_system/hero_tabs.dart';
import 'package:fishbit_finance/core/design_system/magic_bento.dart';
import 'package:fishbit_finance/core/utils/currency_formatters.dart';
import 'package:fishbit_finance/modules/ponds_batches/presentation/providers/ponds_provider.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/batch_sale.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/services/harvest_sale_calculator.dart';
import 'package:fishbit_finance/modules/sales_harvest/presentation/dialogs/confirmar_venta_dialog.dart';
import 'package:fishbit_finance/modules/sales_harvest/presentation/dialogs/venta_rapida_modal.dart';
import 'package:fishbit_finance/modules/sales_harvest/presentation/providers/sales_provider.dart';
import 'package:fishbit_finance/modules/sales_harvest/presentation/widgets/sales_kpi_scorecard.dart';
import 'package:fishbit_finance/modules/sales_harvest/presentation/widgets/sales_trends_chart.dart';

enum _PaymentFilter { all, paid, pending }

class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});

  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  String _searchQuery = '';
  CivilDateRange? _selectedRange;
  SalePresentation? _filtroPresentacion;
  _PaymentFilter _filtroPago = _PaymentFilter.all;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this)
      ..addListener(() {
        if (mounted) setState(() {});
      });
    _searchCtrl.addListener(() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 180), () {
        if (mounted) {
          setState(() => _searchQuery = _searchCtrl.text.trim().toLowerCase());
        }
      });
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  List<BatchSale> _filterSales(List<BatchSale> allSales) {
    return allSales.where((sale) {
      if (sale.anulada) return false;

      if (_selectedRange != null) {
        final saleCivil = CivilDate.fromDate(sale.creadoEn);
        if (_selectedRange!.end != null) {
          if (!saleCivil.isBetween(
            _selectedRange!.start,
            _selectedRange!.end!,
          )) {
            return false;
          }
        } else if (!saleCivil.isSameDay(_selectedRange!.start)) {
          return false;
        }
      }

      if (_filtroPresentacion != null &&
          sale.tipoVenta != _filtroPresentacion) {
        return false;
      }

      if (_filtroPago == _PaymentFilter.paid && !sale.isPagado) {
        return false;
      }
      if (_filtroPago == _PaymentFilter.pending && !sale.isPendienteCobro) {
        return false;
      }

      if (_searchQuery.isNotEmpty) {
        final matchBuyer =
            sale.clienteNombre.toLowerCase().contains(_searchQuery);
        final matchNit =
            (sale.clienteCedulaNit ?? '').toLowerCase().contains(_searchQuery);
        final matchLot = sale.codigoLote.toLowerCase().contains(_searchQuery);
        final matchPond =
            sale.estanqueNombre.toLowerCase().contains(_searchQuery);
        final matchSpecies = sale.especie.toLowerCase().contains(_searchQuery);
        if (!matchBuyer &&
            !matchNit &&
            !matchLot &&
            !matchPond &&
            !matchSpecies) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  bool get _hasActiveFilters =>
      _selectedRange != null ||
      _filtroPresentacion != null ||
      _filtroPago != _PaymentFilter.all ||
      _searchQuery.isNotEmpty;

  void _clearFilters() {
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _selectedRange = null;
      _filtroPresentacion = null;
      _filtroPago = _PaymentFilter.all;
    });
  }

  void _navigateToLiquidator(BuildContext context, BatchSale sale) {
    final pondsState = ref.read(pondsProvider);
    final batch =
        pondsState.batches.where((b) => b.id == sale.loteId).firstOrNull;
    final pondId = sale.estanqueId ?? batch?.estanqueId ?? '';
    final query = [
      'tab=liquidador',
      if (pondId.isNotEmpty) 'pondId=$pondId',
      if (sale.loteId.isNotEmpty) 'batchId=${sale.loteId}',
    ].join('&');
    context.go('/finance?$query');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final state = ref.watch(salesProvider);
    final pendingLiquidations = ref.watch(pendingBatchLiquidationsProvider);
    final clientSummaries = ref.watch(clientCommercialSummariesProvider);

    final filteredSales = _filterSales(state.sales);
    final filteredMetrics = SalesMetricsSummary.fromSales(filteredSales);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButtonLocation: FloatingDockFabLocation.endFloat,
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('fab_nueva_venta'),
        backgroundColor: AppColors.greenBiomass,
        elevation: 6,
        icon: const Icon(
          Icons.add_shopping_cart_rounded,
          color: Colors.white,
          size: 20,
        ),
        label: const Text(
          'Nueva Venta',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 13,
          ),
        ),
        onPressed: () => VentaRapidaModal.show(context),
      ),
      body: CustomScrollView(
        slivers: [
          FishBitHeader(
            onRefresh: () => ref.read(salesProvider.notifier).loadSalesData(),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FadeContent(
                    delay: Duration.zero,
                    child: _buildBrandTitle(context, isDark, state.summary),
                  ),
                  const SizedBox(height: 12),

                  // Banner Inteligente de Articulación: Lotes Cosechados Listos para Liquidar
                  if (pendingLiquidations.isNotEmpty) ...[
                    FadeContent(
                      delay: const Duration(milliseconds: 50),
                      child: _buildPendingLiquidationBanner(
                        context,
                        isDark,
                        pendingLiquidations,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Navegación limpia estilo FishBit Finanzas / Almacén
                  FadeContent(
                    delay: const Duration(milliseconds: 80),
                    child: Center(
                      child: HeroTabsBar(
                        controller: _tabController,
                        borderless: true,
                        iconOnly: true,
                        onTap: (_) => setState(() {}),
                        tabs: const [
                          HeroTabItem(
                            key: Key('tab_sales_despachos'),
                            label: 'Despachos y Cartera',
                            icon: Icons.local_shipping_rounded,
                            accentColor: AppColors.greenBiomass,
                          ),
                          HeroTabItem(
                            key: Key('tab_sales_analitica'),
                            label: 'Analítica y Mermas',
                            icon: Icons.insights_rounded,
                            accentColor: AppColors.cyanWater,
                          ),
                          HeroTabItem(
                            key: Key('tab_sales_compradores'),
                            label: 'Compradores',
                            icon: Icons.storefront_rounded,
                            accentColor: AppColors.purpleAnalytics,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Contenido por Pestaña
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AnimatedBuilder(
                animation: _tabController,
                builder: (context, _) {
                  final Widget tabBody = switch (_tabController.index) {
                    0 => _buildTabDespachos(
                        context,
                        isDark,
                        filteredSales,
                        filteredMetrics,
                        state.summary,
                      ),
                    1 => _buildTabAnalitica(
                        context,
                        isDark,
                        filteredSales,
                        filteredMetrics,
                      ),
                    2 => _buildTabCompradores(
                        context,
                        isDark,
                        clientSummaries,
                      ),
                    _ => const SizedBox.shrink(),
                  };

                  return FadeContent(
                    key: ValueKey<int>(_tabController.index),
                    delay: Duration.zero,
                    duration: const Duration(milliseconds: 300),
                    offsetY: 8,
                    blurSigma: 3,
                    child: tabBody,
                  );
                },
              ),
            ),
          ),
          const SliverDockBottomSpacer(),
        ],
      ),
    );
  }

  Widget _buildBrandTitle(
    BuildContext context,
    bool isDark,
    SalesMetricsSummary globalMetrics,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Fish',
                    style: AppTypography.displayLarge.copyWith(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.7,
                      color: AppColors.cyanWater,
                      shadows: [
                        Shadow(
                          color: AppColors.cyanWater.withValues(alpha: 0.40),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                  ),
                  TextSpan(
                    text: 'Bit',
                    style: AppTypography.displayLarge.copyWith(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.7,
                      color: AppColors.coralAction,
                      shadows: [
                        Shadow(
                          color: AppColors.coralAction.withValues(alpha: 0.40),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                  ),
                  TextSpan(
                    text: ' Sales',
                    style: AppTypography.displayLarge.copyWith(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.7,
                      color: isDark ? Colors.white : AppColors.textPrimaryLight,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: 56,
              height: 3,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: const LinearGradient(
                  colors: [AppColors.greenBiomass, AppColors.cyanWater],
                ),
              ),
            ),
          ],
        ),
        if (globalMetrics.despachosPorCobrarCount > 0)
          InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: () {
              _tabController.animateTo(0);
              setState(() => _filtroPago = _PaymentFilter.pending);
            },
            child: GlassBadge(
              text:
                  '${globalMetrics.despachosPorCobrarCount} por cobrar • ${CurrencyFormatters.formatCOP(globalMetrics.totalPorCobrarCop)}',
              color: AppColors.amberWarning,
              icon: Icons.schedule_rounded,
            ),
          ),
      ],
    );
  }

  Widget _buildPendingLiquidationBanner(
    BuildContext context,
    bool isDark,
    List<PendingBatchLiquidationItem> items,
  ) {
    final first = items.first;
    return InkWell(
      key: const Key('sales_pending_liquidation_banner'),
      borderRadius: BorderRadius.circular(18),
      onTap: () => context.go(
        '/finance?tab=liquidador&pondId=${first.pond.id}&batchId=${first.batch.id}',
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.cyanWater.withValues(alpha: isDark ? 0.12 : 0.08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppColors.cyanWater.withValues(alpha: 0.40),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.cyanWater.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.fact_check_rounded,
                size: 18,
                color: AppColors.accentText(context, AppColors.cyanWater),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    items.length == 1
                        ? 'Lote cosechado listo para liquidar: ${first.pond.nombreLimpio}'
                        : 'Tienes ${items.length} lotes cosechados pendientes de liquidar',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary(context),
                    ),
                  ),
                  Text(
                    '${first.batch.codigoLote} • ${first.totalVivoKg.toStringAsFixed(0)} Kg vendidos (${CurrencyFormatters.formatCOP(first.totalIngresosCop)})',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.cyanWater,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'Liquidar',
                style: TextStyle(
                  color: Color(0xFF0F172A),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── TAB 0: DESPACHOS Y CARTERA OPERATIVA ─────────────────────────────────
  Widget _buildTabDespachos(
    BuildContext context,
    bool isDark,
    List<BatchSale> filteredSales,
    SalesMetricsSummary filteredMetrics,
    SalesMetricsSummary globalMetrics,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Barra compacta de KPI contextual (responde en vivo a los filtros)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.white.withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.glassBorder(context)),
          ),
          child: Row(
            children: [
              Expanded(
                child: _MiniContextMetric(
                  label: _hasActiveFilters ? 'FACTURADO (FILTRO)' : 'FACTURADO',
                  value: CurrencyFormatters.formatCOP(
                    filteredMetrics.totalIngresosBrutos,
                  ),
                  color: AppColors.accentText(context, AppColors.greenBiomass),
                ),
              ),
              Container(
                width: 1,
                height: 28,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: AppColors.divider(context),
              ),
              Expanded(
                child: _MiniContextMetric(
                  label: 'POR COBRAR',
                  value: CurrencyFormatters.formatCOP(
                    filteredMetrics.totalPorCobrarCop,
                  ),
                  color: AppColors.accentText(
                    context,
                    filteredMetrics.totalPorCobrarCop > 0
                        ? AppColors.amberWarning
                        : AppColors.textSecondary(context),
                  ),
                ),
              ),
              Container(
                width: 1,
                height: 28,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: AppColors.divider(context),
              ),
              Expanded(
                child: _MiniContextMetric(
                  label: 'VOLUMEN VIVO',
                  value: CurrencyFormatters.formatKg(
                    filteredMetrics.totalBiomasaVivaKg,
                  ),
                  color: AppColors.accentText(context, AppColors.cyanWater),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Buscador rápido + Selector de rango de fechas
        LayoutBuilder(
          builder: (context, constraints) {
            final searchBox = Container(
              constraints: const BoxConstraints(minHeight: 46),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.glassBorder(context)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: AppColors.textSecondary(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('sales_search_input'),
                      controller: _searchCtrl,
                      style: TextStyle(
                        color: AppColors.textPrimary(context),
                        fontSize: 13,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Buscar comprador, lote o estanque...',
                        hintStyle: TextStyle(
                          color: AppColors.textSecondary(context),
                          fontSize: 12.5,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  if (_searchQuery.isNotEmpty)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.clear_rounded,
                        size: 16,
                        color: AppColors.textSecondary(context),
                      ),
                      onPressed: () => _searchCtrl.clear(),
                    ),
                ],
              ),
            );

            final datePicker = GlassDatePickerField(
              label: 'FILTRAR POR PERÍODO',
              mode: DatePickerSelectionMode.range,
              initialRange: _selectedRange,
              accentColor: AppColors.greenBiomass,
              placeholder: 'Filtrar fechas',
              onRangeChanged: (range) => setState(() => _selectedRange = range),
            );

            if (constraints.maxWidth >= 680) {
              return Row(
                children: [
                  Expanded(flex: 6, child: searchBox),
                  const SizedBox(width: 10),
                  Expanded(flex: 5, child: datePicker),
                ],
              );
            }
            return Column(
              children: [
                searchBox,
                const SizedBox(height: 8),
                datePicker,
              ],
            );
          },
        ),
        const SizedBox(height: 10),

        // Chips ergonómicos (>= 44 dp) de Cartera y Presentación
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _FilterChip(
                key: const Key('filter_payment_all'),
                label: 'Todos',
                isSelected: _filtroPago == _PaymentFilter.all &&
                    _filtroPresentacion == null,
                accentColor: AppColors.greenBiomass,
                onTap: () => setState(() {
                  _filtroPago = _PaymentFilter.all;
                  _filtroPresentacion = null;
                }),
              ),
              const SizedBox(width: 8),
              _FilterChip(
                key: const Key('filter_payment_pending'),
                label: globalMetrics.despachosPorCobrarCount > 0
                    ? 'Por Cobrar (${globalMetrics.despachosPorCobrarCount})'
                    : 'Por Cobrar',
                isSelected: _filtroPago == _PaymentFilter.pending,
                accentColor: AppColors.amberWarning,
                onTap: () => setState(
                  () => _filtroPago = _filtroPago == _PaymentFilter.pending
                      ? _PaymentFilter.all
                      : _PaymentFilter.pending,
                ),
              ),
              const SizedBox(width: 8),
              _FilterChip(
                key: const Key('filter_payment_paid'),
                label: 'Pagados',
                isSelected: _filtroPago == _PaymentFilter.paid,
                accentColor: AppColors.greenBiomass,
                onTap: () => setState(
                  () => _filtroPago = _filtroPago == _PaymentFilter.paid
                      ? _PaymentFilter.all
                      : _PaymentFilter.paid,
                ),
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'Vivo',
                isSelected: _filtroPresentacion == SalePresentation.vivo,
                accentColor: AppColors.cyanWater,
                onTap: () => setState(
                  () => _filtroPresentacion =
                      _filtroPresentacion == SalePresentation.vivo
                          ? null
                          : SalePresentation.vivo,
                ),
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'Media Tripa',
                isSelected:
                    _filtroPresentacion == SalePresentation.medioEviscerado,
                accentColor: AppColors.amberWarning,
                onTap: () => setState(
                  () => _filtroPresentacion =
                      _filtroPresentacion == SalePresentation.medioEviscerado
                          ? null
                          : SalePresentation.medioEviscerado,
                ),
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'Eviscerado',
                isSelected:
                    _filtroPresentacion == SalePresentation.evisceradoCompleto,
                accentColor: AppColors.purpleAnalytics,
                onTap: () => setState(
                  () => _filtroPresentacion =
                      _filtroPresentacion == SalePresentation.evisceradoCompleto
                          ? null
                          : SalePresentation.evisceradoCompleto,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'DESPACHOS REGISTRADOS (${filteredSales.length})',
              style: AppTypography.labelMicro.copyWith(
                color: AppColors.textSecondary(context),
                letterSpacing: 1.3,
              ),
            ),
            if (_hasActiveFilters)
              SizedBox(
                height: 36,
                child: TextButton.icon(
                  onPressed: _clearFilters,
                  icon: const Icon(Icons.filter_alt_off_rounded, size: 14),
                  label: const Text(
                    'Limpiar filtros',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),

        if (filteredSales.isEmpty)
          _buildEmptySalesState(context)
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filteredSales.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final sale = filteredSales[index];
              return _DispatchCard(
                sale: sale,
                seed: 101 + index,
                onTapReceipt: () => ConfirmarVentaDialog.show(
                  context,
                  sale: sale,
                  isReadOnlyReceipt: true,
                  onOpenLiquidator: () => _navigateToLiquidator(context, sale),
                ),
                onMarkPaid: () => _showCollectPaymentDialog(context, sale),
                onCancelSale: () => _showCancelSaleDialog(context, sale),
                onOpenLiquidator: () => _navigateToLiquidator(context, sale),
              );
            },
          ),
      ],
    );
  }

  // ─── TAB 1: ANALÍTICA Y MERMAS ────────────────────────────────────────────
  Widget _buildTabAnalitica(
    BuildContext context,
    bool isDark,
    List<BatchSale> filteredSales,
    SalesMetricsSummary filteredMetrics,
  ) {
    final vivoSales =
        filteredSales.where((s) => s.tipoVenta == SalePresentation.vivo).toList();
    final mediaSales = filteredSales
        .where((s) => s.tipoVenta == SalePresentation.medioEviscerado)
        .toList();
    final eviscSales = filteredSales
        .where((s) => s.tipoVenta == SalePresentation.evisceradoCompleto)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SalesKpiScorecard(metrics: filteredMetrics),
        const SizedBox(height: 14),
        if (filteredSales.isNotEmpty) ...[
          SalesTrendsChart(sales: filteredSales),
          const SizedBox(height: 14),
        ],
        MagicBentoCard(
          seed: 91,
          radius: 20,
          glowColor: AppColors.purpleAnalytics,
          clickEffect: false,
          enableMagnetism: false,
          icon: Icons.layers_rounded,
          title: 'DESGLOSE POR TIPO DE PRESENTACIÓN',
          child: Column(
            children: [
              _PresentationSummaryRow(
                label: 'Pescado Vivo',
                count: vivoSales.length,
                kgVivo: vivoSales.fold(0.0, (a, b) => a + b.effectivePesoVivoKg),
                revenue: vivoSales.fold(0.0, (a, b) => a + b.ingresoBruto),
                color: AppColors.cyanWater,
              ),
              Divider(height: 16, color: AppColors.divider(context)),
              _PresentationSummaryRow(
                label: 'Media Tripa',
                count: mediaSales.length,
                kgVivo:
                    mediaSales.fold(0.0, (a, b) => a + b.effectivePesoVivoKg),
                revenue: mediaSales.fold(0.0, (a, b) => a + b.ingresoBruto),
                color: AppColors.amberWarning,
              ),
              Divider(height: 16, color: AppColors.divider(context)),
              _PresentationSummaryRow(
                label: 'Eviscerado Completo',
                count: eviscSales.length,
                kgVivo:
                    eviscSales.fold(0.0, (a, b) => a + b.effectivePesoVivoKg),
                revenue: eviscSales.fold(0.0, (a, b) => a + b.ingresoBruto),
                color: AppColors.purpleAnalytics,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ─── TAB 2: COMPRADORES (MINI-CRM COMERCIAL) ──────────────────────────────
  Widget _buildTabCompradores(
    BuildContext context,
    bool isDark,
    List<ClientCommercialSummary> summaries,
  ) {
    if (summaries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: Column(
            children: [
              Icon(
                Icons.storefront_outlined,
                size: 48,
                color: AppColors.textTertiary(context),
              ),
              const SizedBox(height: 12),
              Text(
                'Aún no hay compradores frecuentes registrados.\nSe guardan automáticamente al despachar una venta.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary(context),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'DIRECTORIO DE COMPRADORES (${summaries.length})',
          style: AppTypography.labelMicro.copyWith(
            color: AppColors.textSecondary(context),
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: summaries.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final item = summaries[index];
            final hasDebt = item.saldoPendienteCop > 0;

            return MagicBentoCard(
              seed: 141 + index,
              radius: 20,
              glowColor:
                  hasDebt ? AppColors.amberWarning : AppColors.purpleAnalytics,
              clickEffect: false,
              enableMagnetism: false,
              title: item.client.nombre,
              subtitle: [
                if (item.client.cedulaNit != null &&
                    item.client.cedulaNit!.isNotEmpty)
                  'NIT/CC: ${item.client.cedulaNit}',
                if (item.client.telefono != null &&
                    item.client.telefono!.isNotEmpty)
                  item.client.telefono!,
                '${item.comprasCount} compra${item.comprasCount == 1 ? '' : 's'}',
              ].join(' • '),
              trailingWidget: SizedBox(
                height: 40,
                child: OutlinedButton.icon(
                  key: Key('sell_to_client_${item.client.id}'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor:
                        AppColors.accentText(context, AppColors.greenBiomass),
                    side: BorderSide(
                      color: AppColors.greenBiomass.withValues(alpha: 0.5),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.add_shopping_cart_rounded, size: 15),
                  label: const Text(
                    'Vender',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                  onPressed: () => VentaRapidaModal.show(
                    context,
                    initialClient: item.client,
                  ),
                ),
              ),
              child: Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  Text(
                    'Facturado: ${CurrencyFormatters.formatCOP(item.totalCompradoCop)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.accentText(
                        context,
                        AppColors.greenBiomass,
                      ),
                    ),
                  ),
                  Text(
                    'Volumen: ${CurrencyFormatters.formatKg(item.totalKgComprados)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                  if (hasDebt)
                    Text(
                      'Por cobrar: ${CurrencyFormatters.formatCOP(item.saldoPendienteCop)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: AppColors.accentText(
                          context,
                          AppColors.amberWarning,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildEmptySalesState(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: BoxDecoration(
        color: AppColors.glassFill(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.glassBorder(context)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 46,
            color: AppColors.textTertiary(context),
          ),
          const SizedBox(height: 12),
          Text(
            _hasActiveFilters
                ? 'No hay despachos que coincidan con los filtros seleccionados.'
                : 'Aún no hay despachos registrados en este período.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 14),
          if (_hasActiveFilters)
            OutlinedButton.icon(
              onPressed: _clearFilters,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Mostrar todos los despachos'),
            )
          else
            SizedBox(
              width: 220,
              child: GlassButton(
                height: 46,
                label: 'Registrar Primera Venta',
                backgroundColor: AppColors.greenBiomass,
                onPressed: () => VentaRapidaModal.show(context),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showCollectPaymentDialog(
    BuildContext context,
    BatchSale sale,
  ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String selectedMethod = 'Transferencia';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: GlassContainer(
              borderRadius: 22,
              padding: const EdgeInsets.all(20),
              blur: 24,
              opacity: isDark ? 0.20 : 0.96,
              borderColor: AppColors.greenBiomass.withValues(alpha: 0.40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Registrar Cobro de Cartera',
                    style: AppTypography.titleOf(
                      ctx,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${sale.clienteNombre} • ${CurrencyFormatters.formatCOP(sale.ingresoBruto)}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.accentText(ctx, AppColors.greenBiomass),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _FilterChip(
                          label: 'Transferencia',
                          isSelected: selectedMethod == 'Transferencia',
                          accentColor: AppColors.cyanWater,
                          onTap: () => setDialogState(
                            () => selectedMethod = 'Transferencia',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _FilterChip(
                          label: 'Efectivo',
                          isSelected: selectedMethod == 'Efectivo',
                          accentColor: AppColors.greenBiomass,
                          onTap: () =>
                              setDialogState(() => selectedMethod = 'Efectivo'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  GlassButton(
                    key: const Key('confirm_mark_paid_btn'),
                    height: 48,
                    label: 'Confirmar Ingreso a Caja',
                    backgroundColor: AppColors.greenBiomass,
                    onPressed: () => Navigator.of(ctx).pop(true),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (confirmed != true || !context.mounted) return;
    final ok = await ref
        .read(salesProvider.notifier)
        .markSaleAsPaid(sale, metodoPago: selectedMethod);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Pago de ${sale.clienteNombre} registrado ($selectedMethod).'
              : 'No se pudo actualizar el pago.',
        ),
        backgroundColor: ok ? AppColors.greenBiomass : AppColors.coralAction,
      ),
    );
  }

  Future<void> _showCancelSaleDialog(
    BuildContext context,
    BatchSale sale,
  ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final motivoCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: GlassContainer(
            borderRadius: 22,
            padding: const EdgeInsets.all(20),
            blur: 24,
            opacity: isDark ? 0.20 : 0.96,
            borderColor: AppColors.coralAction.withValues(alpha: 0.45),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Anular Despacho y Revertir Biomasa',
                  style: AppTypography.titleOf(
                    ctx,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Se devolverán ${sale.effectivePesoVivoKg.toStringAsFixed(1)} Kg vivos (${CurrencyFormatters.formatInt(sale.cantidadPeces)} peces) al lote ${sale.codigoLote} y quedará registrado en auditoría.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: AppColors.textSecondary(ctx),
                  ),
                ),
                const SizedBox(height: 12),
                GlassFormField(
                  key: const Key('cancel_sale_reason_input'),
                  label: 'MOTIVO DE ANULACIÓN',
                  hint: 'Ej: Error de digitación en kilos de báscula',
                  controller: motivoCtrl,
                  prefixIcon: Icons.edit_note_rounded,
                  accentColor: AppColors.coralAction,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('Volver'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: GlassButton(
                        key: const Key('confirm_cancel_sale_btn'),
                        height: 46,
                        label: 'Anular Despacho',
                        backgroundColor: AppColors.coralAction,
                        onPressed: () => Navigator.of(ctx).pop(true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final motivo = motivoCtrl.text.trim();
    motivoCtrl.dispose();

    if (confirmed != true || !context.mounted) return;
    final ok = await ref.read(salesProvider.notifier).cancelSale(
          sale,
          motivo: motivo,
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Despacho anulado y biomasa devuelta al lote ${sale.codigoLote}.'
              : 'No se pudo anular el despacho.',
        ),
        backgroundColor: ok ? AppColors.amberWarning : AppColors.coralAction,
      ),
    );
  }
}

class _DispatchCard extends StatelessWidget {
  final BatchSale sale;
  final int seed;
  final VoidCallback onTapReceipt;
  final VoidCallback onMarkPaid;
  final VoidCallback onCancelSale;
  final VoidCallback onOpenLiquidator;

  const _DispatchCard({
    required this.sale,
    required this.seed,
    required this.onTapReceipt,
    required this.onMarkPaid,
    required this.onCancelSale,
    required this.onOpenLiquidator,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor =
        sale.isPagado ? AppColors.greenBiomass : AppColors.amberWarning;
    final dateStr =
        '${sale.creadoEn.day.toString().padLeft(2, '0')}/${sale.creadoEn.month.toString().padLeft(2, '0')}/${sale.creadoEn.year}';

    return MagicBentoCard(
      seed: seed,
      radius: 20,
      glowColor: statusColor,
      enableMagnetism: false,
      onTap: onTapReceipt,
      title: sale.clienteNombre,
      subtitle:
          '${sale.clienteCedulaNit != null && sale.clienteCedulaNit!.isNotEmpty ? "NIT/CC: ${sale.clienteCedulaNit} • " : ""}${sale.estanqueNombre} • $dateStr',
      trailingWidget: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlassBadge(
            text: CurrencyFormatters.formatCOP(sale.ingresoBruto),
            color: statusColor,
          ),
          PopupMenuButton<String>(
            key: Key('sale_menu_${sale.id}'),
            icon: Icon(
              Icons.more_vert_rounded,
              size: 18,
              color: AppColors.textSecondary(context),
            ),
            onSelected: (action) {
              switch (action) {
                case 'receipt':
                  onTapReceipt();
                  break;
                case 'paid':
                  onMarkPaid();
                  break;
                case 'liquidate':
                  onOpenLiquidator();
                  break;
                case 'cancel':
                  onCancelSale();
                  break;
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'receipt',
                child: Row(
                  children: [
                    Icon(Icons.receipt_long_rounded, size: 17),
                    SizedBox(width: 8),
                    Text('Ver Remisión'),
                  ],
                ),
              ),
              if (sale.isPendienteCobro)
                const PopupMenuItem(
                  value: 'paid',
                  child: Row(
                    children: [
                      Icon(
                        Icons.payments_rounded,
                        size: 17,
                        color: AppColors.greenBiomass,
                      ),
                      SizedBox(width: 8),
                      Text('Registrar Cobro'),
                    ],
                  ),
                ),
              const PopupMenuItem(
                value: 'liquidate',
                child: Row(
                  children: [
                    Icon(
                      Icons.fact_check_rounded,
                      size: 17,
                      color: AppColors.cyanWater,
                    ),
                    SizedBox(width: 8),
                    Text('Auditar en Liquidador'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'cancel',
                child: Row(
                  children: [
                    Icon(
                      Icons.cancel_outlined,
                      size: 17,
                      color: AppColors.coralAction,
                    ),
                    SizedBox(width: 8),
                    Text('Anular Despacho'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _SaleBadge(tipo: sale.tipoVenta),
              GlassBadge(
                text: sale.isPagado
                    ? 'Pagado • ${sale.metodoPago}'
                    : (sale.isCreditoVencido
                        ? 'Crédito Vencido'
                        : 'Por Cobrar'),
                color: sale.isPagado
                    ? AppColors.greenBiomass
                    : (sale.isCreditoVencido
                        ? AppColors.coralAction
                        : AppColors.amberWarning),
              ),
              if (sale.esCosechaTotal)
                const GlassBadge(
                  text: 'Cosecha 100%',
                  color: AppColors.cyanWater,
                ),
              Text(
                '${sale.especie} (${sale.codigoLote})',
                style: TextStyle(
                  color: AppColors.textSecondary(context),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sale.tipoVenta == SalePresentation.vivo
                          ? '${sale.effectivePesoVivoKg.toStringAsFixed(1)} Kg vivos @ ${CurrencyFormatters.formatCOP(sale.precioUnitarioKg)}/Kg'
                          : '${sale.effectivePesoArregladoKg.toStringAsFixed(1)} Kg arreglados (Vivo: ${sale.effectivePesoVivoKg.toStringAsFixed(1)} Kg)',
                      style: TextStyle(
                        color: AppColors.textPrimary(context),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (sale.cantidadPeces > 0)
                          '${CurrencyFormatters.formatInt(sale.cantidadPeces)} peces',
                        if (sale.tipoVenta != SalePresentation.vivo &&
                            sale.mermaKg > 0)
                          'Merma -${sale.mermaKg.toStringAsFixed(1)} Kg (${sale.mermaPct.toStringAsFixed(1)}%)',
                        'Utilidad: ${CurrencyFormatters.formatCOP(sale.utilidadNeta)} (${sale.margenNetoPct.toStringAsFixed(1)}%)',
                      ].join(' • '),
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (sale.isPendienteCobro) ...[
                const SizedBox(width: 8),
                SizedBox(
                  height: 38,
                  child: ElevatedButton.icon(
                    key: Key('collect_btn_${sale.id}'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.amberWarning,
                      foregroundColor: const Color(0xFF0F172A),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.payments_rounded, size: 15),
                    label: const Text(
                      'Cobrar',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    onPressed: onMarkPaid,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniContextMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniContextMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.labelMicro.copyWith(
            fontSize: 9.5,
            color: AppColors.textSecondary(context),
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w900,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _PresentationSummaryRow extends StatelessWidget {
  final String label;
  final int count;
  final double kgVivo;
  final double revenue;
  final Color color;

  const _PresentationSummaryRow({
    required this.label,
    required this.count,
    required this.kgVivo,
    required this.revenue,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary(context),
                  ),
                ),
                Text(
                  '$count despacho${count == 1 ? '' : 's'} • ${CurrencyFormatters.formatKg(kgVivo)} vivos',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary(context),
                  ),
                ),
              ],
            ),
          ],
        ),
        Text(
          CurrencyFormatters.formatCOP(revenue),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: AppColors.accentText(context, color),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;

  const _FilterChip({
    super.key,
    required this.label,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        constraints: const BoxConstraints(minHeight: 42),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? accentColor.withValues(alpha: isDark ? 0.20 : 0.12)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.white.withValues(alpha: 0.85)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? accentColor.withValues(alpha: 0.70)
                : AppColors.glassBorder(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? AppColors.accentText(context, accentColor)
                : AppColors.textSecondary(context),
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _SaleBadge extends StatelessWidget {
  final SalePresentation tipo;

  const _SaleBadge({required this.tipo});

  @override
  Widget build(BuildContext context) {
    final Color color = switch (tipo) {
      SalePresentation.vivo => AppColors.cyanWater,
      SalePresentation.medioEviscerado => AppColors.amberWarning,
      SalePresentation.evisceradoCompleto => AppColors.purpleAnalytics,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 0.8),
      ),
      child: Text(
        tipo.shortLabel,
        style: TextStyle(
          color: AppColors.accentText(context, color),
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
