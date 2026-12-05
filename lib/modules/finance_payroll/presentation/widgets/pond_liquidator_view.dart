import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:fishbit_finance/core/design_system/app_colors.dart';
import 'package:fishbit_finance/core/design_system/app_typography.dart';
import 'package:fishbit_finance/core/design_system/fade_content.dart';
import 'package:fishbit_finance/core/design_system/glass_badge.dart';
import 'package:fishbit_finance/core/design_system/glass_button.dart';
import 'package:fishbit_finance/core/design_system/glass_container.dart';
import 'package:fishbit_finance/core/design_system/glass_form_field.dart';
import 'package:fishbit_finance/core/design_system/glass_select_field.dart';
import 'package:fishbit_finance/core/design_system/magic_bento.dart';
import 'package:fishbit_finance/core/utils/currency_formatters.dart';
import 'package:fishbit_finance/modules/auth_tenant/domain/models/company.dart';
import 'package:fishbit_finance/modules/auth_tenant/presentation/providers/auth_provider.dart';
import 'package:fishbit_finance/modules/equipment_capex/presentation/providers/equipment_provider.dart';
import 'package:fishbit_finance/modules/feeding_nutrition/presentation/providers/nutrition_provider.dart';
import 'package:fishbit_finance/modules/finance_payroll/domain/models/pond_liquidation_report.dart';
import 'package:fishbit_finance/modules/finance_payroll/domain/services/pond_liquidation_engine.dart';
import 'package:fishbit_finance/modules/finance_payroll/presentation/providers/finance_provider.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/fish_batch.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/pond.dart';
import 'package:fishbit_finance/modules/ponds_batches/presentation/providers/ponds_provider.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/batch_sale.dart';
import 'package:fishbit_finance/modules/sales_harvest/presentation/providers/sales_provider.dart';
import 'package:fishbit_finance/modules/water_quality/presentation/providers/water_quality_provider.dart';

/// Vista minimalista Glassmorphism de 4 Cristales para el Liquidador de Estanques y Lotes,
/// articulada de extremo a extremo con FishBit Sales.
class PondLiquidatorView extends ConsumerStatefulWidget {
  final Map<String, double> preciosPorEspecie;
  final double precioBaseMercado;
  final String? initialPondId;
  final String? initialBatchId;

  const PondLiquidatorView({
    super.key,
    required this.preciosPorEspecie,
    required this.precioBaseMercado,
    this.initialPondId,
    this.initialBatchId,
  });

  @override
  ConsumerState<PondLiquidatorView> createState() => _PondLiquidatorViewState();
}

class _PondLiquidatorViewState extends ConsumerState<PondLiquidatorView> {
  String? _selectedPondId;
  String? _selectedBatchId;
  final TextEditingController _biomasaCtrl = TextEditingController();
  final TextEditingController _pesoPromCtrl = TextEditingController();
  final TextEditingController _precioKgCtrl = TextEditingController();

  bool _showHiddenMortalityDetail = false;
  bool _showCostDetail = false;

  @override
  void didUpdateWidget(covariant PondLiquidatorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.initialPondId != null &&
            widget.initialPondId != oldWidget.initialPondId) ||
        (widget.initialBatchId != null &&
            widget.initialBatchId != oldWidget.initialBatchId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _applyDeepLinkSelection();
      });
    }
  }

  @override
  void dispose() {
    _biomasaCtrl.dispose();
    _pesoPromCtrl.dispose();
    _precioKgCtrl.dispose();
    super.dispose();
  }

  void _applyDeepLinkSelection() {
    final pondsState = ref.read(pondsProvider);
    final company = ref.read(authProvider).currentCompany;
    final sales = ref.read(salesProvider).activeSales;
    final liquidations = ref.read(financeProvider).liquidations;

    final targetPondId = widget.initialPondId;
    if (targetPondId == null || targetPondId.isEmpty) return;

    final pond =
        pondsState.ponds.where((p) => p.id == targetPondId).firstOrNull;
    if (pond != null) {
      _selectPond(
        pond,
        pondsState.batches,
        company,
        sales: sales,
        liquidations: liquidations,
        preferredBatchId: widget.initialBatchId,
      );
    }
  }

  /// Ordena los lotes de un estanque priorizando:
  /// 1) Lotes cosechados recientemente aún no liquidados (con ventas en FishSales)
  /// 2) Lotes activos en cultivo (incluyendo policultivo)
  /// 3) Lotes históricos más recientes primero
  List<FishBatch> _sortedBatchesForPond(
    String pondId,
    List<FishBatch> batches,
    Set<String> liquidatedBatchIds,
  ) {
    final list = batches.where((b) => b.estanqueId == pondId).toList();
    list.sort((a, b) {
      final aUnliqHarvested = a.estado == BatchStatus.harvested &&
          !liquidatedBatchIds.contains(a.id);
      final bUnliqHarvested = b.estado == BatchStatus.harvested &&
          !liquidatedBatchIds.contains(b.id);
      if (aUnliqHarvested != bUnliqHarvested) {
        return aUnliqHarvested ? -1 : 1;
      }
      final aActive = a.estado == BatchStatus.active;
      final bActive = b.estado == BatchStatus.active;
      if (aActive != bActive) return aActive ? -1 : 1;
      return b.creadoEn.compareTo(a.creadoEn);
    });
    return list;
  }

  List<BatchSale> _findMatchingSales({
    required Pond pond,
    required FishBatch? batch,
    required List<BatchSale> activeSales,
  }) {
    if (batch != null) {
      final byBatch =
          activeSales.where((s) => s.loteId == batch.id).toList();
      if (byBatch.isNotEmpty) return byBatch;
    }
    return activeSales.where((s) {
      if (s.estanqueId != null && s.estanqueId == pond.id) return true;
      return s.estanqueNombre.trim().toLowerCase() ==
          pond.nombreLimpio.trim().toLowerCase();
    }).toList();
  }

  void _selectPond(
    Pond pond,
    List<FishBatch> batches,
    Company? company, {
    required List<BatchSale> sales,
    required List<PondLiquidationRecord> liquidations,
    String? preferredBatchId,
  }) {
    final liquidatedIds = liquidations
        .map((l) => l.loteId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();
    final pondBatches =
        _sortedBatchesForPond(pond.id, batches, liquidatedIds);
    final batch = (preferredBatchId != null
            ? pondBatches.where((b) => b.id == preferredBatchId).firstOrNull
            : null) ??
        pondBatches.firstOrNull;

    _applyPondAndBatch(
      pond: pond,
      batch: batch,
      company: company,
      activeSales: sales,
    );
  }

  void _applyPondAndBatch({
    required Pond pond,
    required FishBatch? batch,
    required Company? company,
    required List<BatchSale> activeSales,
  }) {
    final matchingSales = _findMatchingSales(
      pond: pond,
      batch: batch,
      activeSales: activeSales,
    );

    final especie = batch?.especie.isNotEmpty == true
        ? batch!.especie
        : (pond.especieActual.isNotEmpty ? pond.especieActual : 'Tilapia Roja');
    final suggestedPrice =
        widget.preciosPorEspecie[especie] ?? widget.precioBaseMercado;

    setState(() {
      _selectedPondId = pond.id;
      _selectedBatchId = batch?.id;

      // Si el lote tiene ventas registradas en FishSales y ya fue cosechado (o tiene cosecha total),
      // pre-conciliar automáticamente sus cifras comerciales reales.
      final shouldAutofillSales = matchingSales.isNotEmpty &&
          (batch?.estado == BatchStatus.harvested ||
              pond.biomasaKg <= 0 ||
              matchingSales.any((s) => s.esCosechaTotal));

      if (shouldAutofillSales) {
        _populateControllersFromSales(matchingSales);
        return;
      }

      if ((batch?.biomasaActualKg ?? 0) > 0) {
        _biomasaCtrl.text = batch!.biomasaActualKg.toStringAsFixed(1);
      } else if (pond.biomasaKg > 0) {
        _biomasaCtrl.text = pond.biomasaKg.toStringAsFixed(1);
      } else if (matchingSales.isNotEmpty) {
        _populateControllersFromSales(matchingSales);
        return;
      } else {
        _biomasaCtrl.clear();
      }

      if ((batch?.pesoActualGramos ?? 0) > 1.0) {
        _pesoPromCtrl.text = batch!.pesoActualGramos.toStringAsFixed(0);
      } else if (company != null) {
        _pesoPromCtrl.text =
            company.getTargetHarvestWeightGrams(especie).toStringAsFixed(0);
      } else {
        _pesoPromCtrl.text = '500';
      }

      _precioKgCtrl.text = CurrencyFormatters.formatCOP(suggestedPrice);
    });
  }

  void _populateControllersFromSales(List<BatchSale> matchingSales) {
    final totalBio =
        matchingSales.fold(0.0, (s, v) => s + v.effectivePesoVivoKg);
    final totalPeces = matchingSales.fold(0, (s, v) => s + v.cantidadPeces);
    final totalIngresos = matchingSales.fold(0.0, (s, v) => s + v.ingresoBruto);

    final avgWeightG = totalPeces > 0 && totalBio > 0
        ? ((totalBio * 1000.0) / totalPeces)
        : (matchingSales.first.pesoPromedioG ?? 500.0);
    final avgPriceKg = totalBio > 0
        ? (totalIngresos / totalBio)
        : matchingSales.first.precioUnitarioKg;

    _biomasaCtrl.text = totalBio.toStringAsFixed(1);
    _pesoPromCtrl.text = avgWeightG.toStringAsFixed(0);
    if (avgPriceKg > 0) {
      _precioKgCtrl.text = CurrencyFormatters.formatCOP(avgPriceKg);
    }
  }

  void _autofillFromSales(List<BatchSale> matchingSales) {
    if (matchingSales.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _populateControllersFromSales(matchingSales);
    });
  }

  double _parseDecimal(String raw) {
    final cleaned = raw.trim().replaceAll(' ', '').replaceAll(',', '.');
    return double.tryParse(cleaned) ?? 0.0;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final authState = ref.watch(authProvider);
    final company = authState.currentCompany;
    final pondsState = ref.watch(pondsProvider);
    final financeState = ref.watch(financeProvider);
    final equipmentState = ref.watch(equipmentProvider);
    final waterState = ref.watch(waterQualityProvider);
    final nutritionState = ref.watch(nutritionProvider);
    final salesState = ref.watch(salesProvider);
    final pendingItems = ref.watch(pendingBatchLiquidationsProvider);

    final activeSales = salesState.activeSales;
    final liquidatedIds = financeState.liquidations
        .map((l) => l.loteId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();

    final availablePonds = pondsState.ponds.where((p) => !p.isDeleted).toList()
      ..sort((a, b) {
        final aPending = pendingItems.any((item) => item.pond.id == a.id) ? 0 : 1;
        final bPending = pendingItems.any((item) => item.pond.id == b.id) ? 0 : 1;
        if (aPending != bPending) return aPending.compareTo(bPending);

        final aActive = a.estado == PondStatus.active ? 0 : 1;
        final bActive = b.estado == PondStatus.active ? 0 : 1;
        if (aActive != bActive) return aActive.compareTo(bActive);
        return a.nombreLimpio.compareTo(b.nombreLimpio);
      });

    // Selección automática inicial (respetando deep-link desde FishSales si viene en URL)
    if (_selectedPondId == null && availablePonds.isNotEmpty) {
      final initial = (widget.initialPondId != null
              ? availablePonds
                  .where((p) => p.id == widget.initialPondId)
                  .firstOrNull
              : null) ??
          availablePonds.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedPondId == null) {
          _selectPond(
            initial,
            pondsState.batches,
            company,
            sales: activeSales,
            liquidations: financeState.liquidations,
            preferredBatchId: widget.initialBatchId,
          );
        }
      });
    }

    final selectedPond =
        availablePonds.where((p) => p.id == _selectedPondId).firstOrNull;
    final pondBatches = selectedPond != null
        ? _sortedBatchesForPond(
            selectedPond.id,
            pondsState.batches,
            liquidatedIds,
          )
        : const <FishBatch>[];

    final selectedBatch = (_selectedBatchId != null
            ? pondBatches.where((b) => b.id == _selectedBatchId).firstOrNull
            : null) ??
        pondBatches.firstOrNull;

    final matchingSales = selectedPond == null
        ? const <BatchSale>[]
        : _findMatchingSales(
            pond: selectedPond,
            batch: selectedBatch,
            activeSales: activeSales,
          );

    final biomasaInput = _parseDecimal(_biomasaCtrl.text);
    final pesoPromInput = _parseDecimal(_pesoPromCtrl.text);
    final precioKgInput = CurrencyFormatters.parseCOP(_precioKgCtrl.text);
    final effectivePrecioKg =
        precioKgInput > 0 ? precioKgInput : widget.precioBaseMercado;

    final bool hasValidInputs =
        selectedPond != null && biomasaInput > 0 && pesoPromInput > 0;

    final PondLiquidationReport? report = hasValidInputs
        ? PondLiquidationEngine.evaluate(
            pond: selectedPond,
            batch: selectedBatch,
            biomasaRealVendidaKg: biomasaInput,
            pesoPromedioFinalG: pesoPromInput,
            precioVentaKg: effectivePrecioKg,
            totalBiomasaGranjaKg: pondsState.biomasaTotalKg,
            totalNominaFijaGranja: financeState.totalCostoNomina,
            jornalesGranja: financeState.jornales,
            totalEnergiaGranja: financeState.totalCostoEnergia,
            totalDepreciacionCapexMes:
                equipmentState.depreciacionDiariaTotal * 30.0,
            depreciacionDiariaCapex: equipmentState.depreciacionDiariaTotal,
            batchSales: matchingSales,
            waterParameters: waterState.recentParameters,
            feedingRecords: nutritionState.records,
            fcaObjetivo: company?.fcrObjetivo ?? 1.25,
            pesoMetaCosechaG: company != null
                ? company.getTargetHarvestWeightGrams(
                    selectedBatch?.especie ?? selectedPond.especieActual,
                  )
                : 500.0,
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ─── BANNER DE LOTES COSECHADOS EN FISHSALES PENDIENTES DE LIQUIDAR ─
        if (pendingItems.isNotEmpty) ...[
          _buildPendingHarvestStrip(
            context: context,
            isDark: isDark,
            pendingItems: pendingItems,
            company: company,
            activeSales: activeSales,
          ),
          const SizedBox(height: 12),
        ],

        // ─── CRISTAL 1: CAPTURA Y CONCILIACIÓN COMERCIAL FISHSALES ─────────
        FadeContent(
          delay: Duration.zero,
          child: _buildCaptureCrystal(
            context: context,
            isDark: isDark,
            availablePonds: availablePonds,
            allBatches: pondsState.batches,
            pondBatches: pondBatches,
            selectedPond: selectedPond,
            selectedBatch: selectedBatch,
            company: company,
            activeSales: activeSales,
            liquidations: financeState.liquidations,
            liquidatedIds: liquidatedIds,
            matchingSales: matchingSales,
            report: report,
          ),
        ),

        if (report != null) ...[
          const SizedBox(height: 14),

          // ─── CRISTAL 2: ESTABILIDAD + LO POSITIVO PRIMERO ─────────────────
          FadeContent(
            delay: const Duration(milliseconds: 70),
            child: _buildStabilityAndStrengthsRow(isDark, report),
          ),
          const SizedBox(height: 14),

          // ─── CRISTAL 3: MORTALIDAD OCULTA + CÁPSULA FCA Y AGUA ────────────
          FadeContent(
            delay: const Duration(milliseconds: 140),
            child: _buildHiddenMortalityAndFcaCrystal(context, isDark, report),
          ),
          const SizedBox(height: 14),

          // ─── CRISTAL 4: IMPACTO DE COSTOS, MANO DE OBRA Y GUARDADO ────────
          FadeContent(
            delay: const Duration(milliseconds: 210),
            child: _buildCostsAndSaveCrystal(
              context,
              isDark,
              report,
              selectedBatch: selectedBatch,
            ),
          ),
        ],

        if (financeState.liquidations.isNotEmpty) ...[
          const SizedBox(height: 20),
          _buildSavedLiquidationsSection(
            context,
            isDark,
            financeState.liquidations,
          ),
        ],
      ],
    );
  }

  Widget _buildPendingHarvestStrip({
    required BuildContext context,
    required bool isDark,
    required List<PendingBatchLiquidationItem> pendingItems,
    required Company? company,
    required List<BatchSale> activeSales,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.greenBiomass.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.greenBiomass.withValues(alpha: 0.38),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 16,
                color: AppColors.accentText(context, AppColors.greenBiomass),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'COSECHAS LISTAS PARA LIQUIDAR DESDE FISHSALES (${pendingItems.length})',
                  style: AppTypography.labelMicro.copyWith(
                    color:
                        AppColors.accentText(context, AppColors.greenBiomass),
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: pendingItems.map((item) {
                final isSel = _selectedBatchId == item.batch.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    key: Key('pending_liq_chip_${item.batch.id}'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _applyPondAndBatch(
                        pond: item.pond,
                        batch: item.batch,
                        company: company,
                        activeSales: activeSales,
                      );
                    },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 42),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: isSel
                            ? AppColors.greenBiomass.withValues(alpha: 0.22)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.06)
                                : Colors.white),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSel
                              ? AppColors.greenBiomass
                              : AppColors.glassBorder(context),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.pool_rounded,
                            size: 15,
                            color: AppColors.accentText(
                              context,
                              AppColors.cyanWater,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${item.pond.sigla} • ${item.batch.especie} (${item.totalVivoKg.toStringAsFixed(0)} Kg)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCaptureCrystal({
    required BuildContext context,
    required bool isDark,
    required List<Pond> availablePonds,
    required List<FishBatch> allBatches,
    required List<FishBatch> pondBatches,
    required Pond? selectedPond,
    required FishBatch? selectedBatch,
    required Company? company,
    required List<BatchSale> activeSales,
    required List<PondLiquidationRecord> liquidations,
    required Set<String> liquidatedIds,
    required List<BatchSale> matchingSales,
    required PondLiquidationReport? report,
  }) {
    final pondOptions = availablePonds.map((pond) {
      final sorted = _sortedBatchesForPond(pond.id, allBatches, liquidatedIds);
      final topBatch = sorted.firstOrNull;
      final especie = topBatch?.especie.isNotEmpty == true
          ? topBatch!.especie
          : (pond.especieActual.isNotEmpty ? pond.especieActual : 'Disponible');
      final bioText = pond.biomasaKg > 0
          ? '${pond.biomasaKg.toStringAsFixed(0)} Kg en agua'
          : (topBatch?.estado == BatchStatus.harvested
              ? 'Cosechado'
              : 'Sin biomasa');

      return GlassSelectOption<String>(
        value: pond.id,
        label: '${pond.sigla} • ${pond.nombreLimpio}',
        subtitle: '$especie • $bioText',
        icon: Icons.water_rounded,
        badgeText: pond.estado == PondStatus.active ? 'Activo' : 'Cosechado/Libre',
        badgeColor: pond.estado == PondStatus.active
            ? AppColors.cyanWater
            : AppColors.greenBiomass,
      );
    }).toList();

    final batchOptions = pondBatches.map((b) {
      final isLiq = liquidatedIds.contains(b.id);
      final statusLabel = b.estado == BatchStatus.harvested
          ? (isLiq ? 'Liquidado' : 'Por Liquidar')
          : 'En Cultivo';
      return GlassSelectOption<String>(
        value: b.id,
        label: '${b.especie} • ${b.codigoLote}',
        subtitle:
            'Sembrado: ${CurrencyFormatters.formatInt(b.cantidadInicialPeces)} peces • Día ${b.diasDeCultivo}',
        icon: Icons.set_meal_rounded,
        badgeText: statusLabel,
        badgeColor: b.estado == BatchStatus.harvested && !isLiq
            ? AppColors.amberWarning
            : (isLiq ? AppColors.purpleAnalytics : AppColors.cyanWater),
      );
    }).toList();

    return GlassContainer(
      borderRadius: 22,
      blur: 18,
      opacity: isDark ? 0.10 : 0.90,
      borderColor: AppColors.cyanWater.withValues(alpha: isDark ? 0.30 : 0.25),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppColors.cyanWater.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.fact_check_rounded,
                        size: 17,
                        color: AppColors.cyanWater,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LIQUIDADOR DE ESTANQUES',
                            style: AppTypography.labelMicro.copyWith(
                              color: AppColors.accentText(
                                context,
                                AppColors.cyanWater,
                              ),
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.0,
                            ),
                          ),
                          Text(
                            'Concilia cosechas de FishSales, mermas, FCA y utilidad real',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => context.go('/sales'),
                icon: const Icon(Icons.point_of_sale_rounded, size: 15),
                label: const Text(
                  'FishSales',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (availablePonds.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Crea un estanque primero para poder simular o registrar una liquidación.',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary(context),
                ),
              ),
            )
          else ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final pondSelect = GlassSelectField<String>(
                  key: const Key('liquidator_pond_select'),
                  label: 'ESTANQUE A LIQUIDAR',
                  placeholder: 'Seleccionar estanque...',
                  value: selectedPond?.id,
                  accentColor: AppColors.cyanWater,
                  leadingIcon: Icons.water_drop_rounded,
                  options: pondOptions,
                  onChanged: (val) {
                    if (val == null) return;
                    final pond =
                        availablePonds.where((p) => p.id == val).firstOrNull;
                    if (pond != null) {
                      _selectPond(
                        pond,
                        allBatches,
                        company,
                        sales: activeSales,
                        liquidations: liquidations,
                      );
                    }
                  },
                );

                if (pondBatches.length <= 1) {
                  return pondSelect;
                }

                final batchSelect = GlassSelectField<String>(
                  key: const Key('liquidator_batch_select'),
                  label: 'LOTE / CICLO (POLICULTIVO O HISTÓRICO)',
                  placeholder: 'Seleccionar lote...',
                  value: selectedBatch?.id,
                  accentColor: AppColors.greenBiomass,
                  leadingIcon: Icons.set_meal_rounded,
                  options: batchOptions,
                  onChanged: (val) {
                    if (val == null || selectedPond == null) return;
                    final batch =
                        pondBatches.where((b) => b.id == val).firstOrNull;
                    _applyPondAndBatch(
                      pond: selectedPond,
                      batch: batch,
                      company: company,
                      activeSales: activeSales,
                    );
                  },
                );

                if (constraints.maxWidth >= 640) {
                  return Row(
                    children: [
                      Expanded(child: pondSelect),
                      const SizedBox(width: 10),
                      Expanded(child: batchSelect),
                    ],
                  );
                }
                return Column(
                  children: [
                    pondSelect,
                    const SizedBox(height: 10),
                    batchSelect,
                  ],
                );
              },
            ),

            // Tarjeta de Trazabilidad y Conciliación Comercial con FishSales
            if (matchingSales.isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildFishSalesReconciliationCard(
                context: context,
                isDark: isDark,
                matchingSales: matchingSales,
              ),
            ],

            const SizedBox(height: 12),

            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 600;
                final biomasaField = GlassFormField(
                  key: const Key('liquidator_biomasa_input'),
                  label: 'BIOMASA VIVA COSECHADA (KG)',
                  controller: _biomasaCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  prefixIcon: Icons.scale_rounded,
                  accentColor: AppColors.cyanWater,
                  hint: 'Ej. 10854',
                  onChanged: (_) => setState(() {}),
                );
                final pesoField = GlassFormField(
                  key: const Key('liquidator_peso_input'),
                  label: 'PESO PROMEDIO FINAL (G)',
                  controller: _pesoPromCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  prefixIcon: Icons.straighten_rounded,
                  accentColor: AppColors.cyanWater,
                  hint: 'Ej. 600',
                  onChanged: (_) => setState(() {}),
                );
                final precioField = GlassFormField(
                  key: const Key('liquidator_precio_input'),
                  label: 'PRECIO PROM. VIVO (\$ / KG)',
                  controller: _precioKgCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [CurrencyInputFormatter()],
                  prefixIcon: Icons.sell_rounded,
                  accentColor: AppColors.greenBiomass,
                  hint: 'Ej. \$ 11.000',
                  onChanged: (_) => setState(() {}),
                );

                if (isWide) {
                  return Row(
                    children: [
                      Expanded(flex: 4, child: biomasaField),
                      const SizedBox(width: 10),
                      Expanded(flex: 4, child: pesoField),
                      const SizedBox(width: 10),
                      Expanded(flex: 4, child: precioField),
                    ],
                  );
                }
                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: biomasaField),
                        const SizedBox(width: 10),
                        Expanded(child: pesoField),
                      ],
                    ),
                    const SizedBox(height: 10),
                    precioField,
                  ],
                );
              },
            ),

            if (report != null) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : Colors.black.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color:
                        isDark ? Colors.white10 : AppColors.glassBorderLight,
                  ),
                ),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.groups_2_rounded,
                          size: 15,
                          color: AppColors.accentText(
                            context,
                            AppColors.cyanWater,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          report.usaConteoRealFishSales
                              ? 'Peces cosechados (FishSales): ${CurrencyFormatters.formatInt(report.poblacionProbableFinal)}'
                              : 'Población probable: ${CurrencyFormatters.formatInt(report.poblacionProbableFinal)} peces',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Esperada en sistema: ${CurrencyFormatters.formatInt(report.poblacionEsperadaViva)} peces',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                    Text(
                      'Supervivencia real: ${report.supervivenciaRealPct.toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.accentText(
                          context,
                          report.supervivenciaRealPct >= 85
                              ? AppColors.greenBiomass
                              : AppColors.amberWarning,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildFishSalesReconciliationCard({
    required BuildContext context,
    required bool isDark,
    required List<BatchSale> matchingSales,
  }) {
    final totalVivo =
        matchingSales.fold<double>(0.0, (a, s) => a + s.effectivePesoVivoKg);
    final totalArreglado = matchingSales.fold<double>(
      0.0,
      (a, s) => a + s.effectivePesoArregladoKg,
    );
    final totalMerma =
        matchingSales.fold<double>(0.0, (a, s) => a + s.mermaKg);
    final mermaPct = totalVivo > 0 ? (totalMerma / totalVivo) * 100.0 : 0.0;
    final totalCop =
        matchingSales.fold<double>(0.0, (a, s) => a + s.ingresoBruto);
    final porCobrarCop = matchingSales
        .where((s) => s.isPendienteCobro)
        .fold<double>(0.0, (a, s) => a + s.ingresoBruto);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.greenBiomass.withValues(alpha: isDark ? 0.10 : 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.greenBiomass.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      Icons.link_rounded,
                      size: 16,
                      color:
                          AppColors.accentText(context, AppColors.greenBiomass),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'CONCILIACIÓN FISHSALES (${matchingSales.length} despacho${matchingSales.length == 1 ? '' : 's'})',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: AppColors.accentText(
                            context,
                            AppColors.greenBiomass,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                key: const Key('liquidator_autofill_sales_chip'),
                onTap: () => _autofillFromSales(matchingSales),
                borderRadius: BorderRadius.circular(99),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.greenBiomass.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.sync_rounded,
                        size: 13,
                        color: AppColors.accentText(
                          context,
                          AppColors.greenBiomass,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Sincronizar cifras',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.accentText(
                            context,
                            AppColors.greenBiomass,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              Text(
                'Facturado real: ${CurrencyFormatters.formatCOP(totalCop)}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary(context),
                ),
              ),
              Text(
                totalMerma > 0
                    ? 'Canal: ${totalVivo.toStringAsFixed(0)} Kg vivos → ${totalArreglado.toStringAsFixed(0)} Kg arreglados (Merma ${mermaPct.toStringAsFixed(1)}%)'
                    : 'Volumen vivo: ${totalVivo.toStringAsFixed(1)} Kg (0% merma)',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary(context),
                ),
              ),
              if (porCobrarCop > 0)
                Text(
                  'En cartera: ${CurrencyFormatters.formatCOP(porCobrarCop)}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color:
                        AppColors.accentText(context, AppColors.amberWarning),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStabilityAndStrengthsRow(
    bool isDark,
    PondLiquidationReport report,
  ) {
    final scoreColor = report.scoreEstabilidad >= 80
        ? AppColors.greenBiomass
        : (report.scoreEstabilidad >= 62
            ? AppColors.amberWarning
            : AppColors.coralAction);

    final stabilityCard = MagicBentoCard(
      seed: 81,
      radius: 20,
      glowColor: scoreColor,
      title: 'ESTABILIDAD DEL CICLO',
      icon: Icons.donut_large_rounded,
      child: Row(
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 64,
                  height: 64,
                  child: CircularProgressIndicator(
                    value: (report.scoreEstabilidad / 100.0).clamp(0.0, 1.0),
                    strokeWidth: 6,
                    strokeCap: StrokeCap.round,
                    backgroundColor: isDark ? Colors.white12 : Colors.black12,
                    valueColor: AlwaysStoppedAnimation<Color>(scoreColor),
                  ),
                ),
                Text(
                  '${report.scoreEstabilidad}%',
                  style: AppTypography.numberKpi.copyWith(
                    fontSize: 16,
                    color: scoreColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  report.etiquetaEstabilidad,
                  style: AppTypography.titleSmall.copyWith(
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : AppColors.textPrimaryLight,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  report.resumenEstabilidad,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final strengthsCard = MagicBentoCard(
      seed: 83,
      radius: 20,
      glowColor: AppColors.greenBiomass,
      title: 'COMPORTAMIENTO POSITIVO',
      icon: Icons.verified_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: report.fortalezasPositivas.map((item) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1.5),
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 15,
                    color: AppColors.greenBiomass,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : AppColors.textPrimaryLight,
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 680) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: stabilityCard),
                const SizedBox(width: 12),
                Expanded(child: strengthsCard),
              ],
            ),
          );
        }
        return Column(
          children: [
            stabilityCard,
            const SizedBox(height: 12),
            strengthsCard,
          ],
        );
      },
    );
  }

  Widget _buildHiddenMortalityAndFcaCrystal(
    BuildContext context,
    bool isDark,
    PondLiquidationReport report,
  ) {
    final hasHiddenLoss = report.mortalidadOcultaPeces > 0;
    final accent =
        hasHiddenLoss ? AppColors.coralAction : AppColors.greenBiomass;

    final waterAccent = switch (report.waterCoverageStatus) {
      WaterCoverageStatus.insufficient => AppColors.amberWarning,
      WaterCoverageStatus.withAlerts => AppColors.coralAction,
      WaterCoverageStatus.optimal => AppColors.greenBiomass,
    };

    return MagicBentoCard(
      seed: 89,
      radius: 20,
      glowColor: accent,
      enableMagnetism: false,
      clickEffect: false,
      icon: hasHiddenLoss
          ? Icons.visibility_off_rounded
          : Icons.check_circle_outline_rounded,
      title: 'MORTALIDAD OCULTA Y CONVERSIÓN (FCA)',
      trailingWidget: GlassBadge(
        text: hasHiddenLoss
            ? '${CurrencyFormatters.formatInt(report.mortalidadOcultaPeces)} peces (${report.mortalidadOcultaPct.toStringAsFixed(1)}%)'
            : '0 bajas ocultas',
        color: accent,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 520;
              final tileAlevino = _buildMiniLossTile(
                context: context,
                isDark: isDark,
                label: 'Alevino perdido',
                value: CurrencyFormatters.formatCOP(report.perdidaAlevinoCop),
                sub: 'Semilla no cosechada',
                color:
                    hasHiddenLoss ? AppColors.amberWarning : AppColors.greenBiomass,
              );
              final tileAlimento = _buildMiniLossTile(
                context: context,
                isDark: isDark,
                label: 'Alimento perdido',
                value: CurrencyFormatters.formatCOP(report.perdidaAlimentoCop),
                sub: '${report.alimentoPerdidoKg.toStringAsFixed(1)} Kg estimados',
                color:
                    hasHiddenLoss ? AppColors.coralAction : AppColors.greenBiomass,
              );
              final tileVenta = _buildMiniLossTile(
                context: context,
                isDark: isDark,
                label: 'Venta no percibida',
                value:
                    CurrencyFormatters.formatCOP(report.ventaNoPercibidaCop),
                sub:
                    '${report.biomasaNoCosechadaKg.toStringAsFixed(1)} Kg potenciales',
                color: hasHiddenLoss
                    ? AppColors.purpleAnalytics
                    : AppColors.greenBiomass,
              );

              if (isNarrow) {
                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: tileAlevino),
                        const SizedBox(width: 8),
                        Expanded(child: tileAlimento),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(width: double.infinity, child: tileVenta),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: tileAlevino),
                  const SizedBox(width: 10),
                  Expanded(child: tileAlimento),
                  const SizedBox(width: 10),
                  Expanded(child: tileVenta),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(
                () => _showHiddenMortalityDetail = !_showHiddenMortalityDetail,
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _showHiddenMortalityDetail
                          ? 'Ocultar detalle'
                          : 'Ver detalle',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.accentText(context, AppColors.cyanWater),
                      ),
                    ),
                    Icon(
                      _showHiddenMortalityDetail
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: AppColors.accentText(context, AppColors.cyanWater),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_showHiddenMortalityDetail) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.025),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  Text(
                    'Base sembrada neta: ${CurrencyFormatters.formatInt(report.poblacionSembradaBase)} peces',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                  Text(
                    'Bajas anotadas en bitácora: ${CurrencyFormatters.formatInt(report.mortalidadReportadaPeces)} peces',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                  Text(
                    'Capital hundido real perdido (Alevino + Alimento): ${CurrencyFormatters.formatCOP(report.capitalHundidoPerdidoCop)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: waterAccent.withValues(alpha: isDark ? 0.10 : 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: waterAccent.withValues(alpha: 0.32)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.water_drop_rounded,
                          size: 16,
                          color: waterAccent,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          report.fcaReal > 0
                              ? 'FCA Real: ${report.fcaReal.toStringAsFixed(2)} : 1'
                              : 'FCA Real: Sin raciones',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Meta: ${report.fcaObjetivo.toStringAsFixed(2)} : 1',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  report.fcaDiagnosticMessage,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: AppColors.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  report.waterRecommendationMessage,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accentText(context, waterAccent),
                  ),
                ),
                if (report.waterCoverageStatus !=
                    WaterCoverageStatus.optimal) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: InkWell(
                      onTap: () => context.go('/bitacora'),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Ir a Bitácora de Agua',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color:
                                    AppColors.accentText(context, waterAccent),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 14,
                              color:
                                  AppColors.accentText(context, waterAccent),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniLossTile({
    required BuildContext context,
    required bool isDark,
    required String label,
    required String value,
    required String sub,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.black.withValues(alpha: 0.025),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white10 : AppColors.glassBorderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppTypography.numberKpi.copyWith(
                fontSize: 16,
                color: AppColors.accentText(context, color),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: AppColors.textSecondary(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCostsAndSaveCrystal(
    BuildContext context,
    bool isDark,
    PondLiquidationReport report, {
    required FishBatch? selectedBatch,
  }) {
    final laborColor = report.hasHighLaborAlert
        ? AppColors.amberWarning
        : AppColors.greenBiomass;
    final profitColor = report.utilidadRealCop >= 0
        ? AppColors.greenBiomass
        : AppColors.coralAction;

    int flexOf(double pct) => math.max(1, pct.round());

    return MagicBentoCard(
      seed: 97,
      radius: 20,
      glowColor: AppColors.cyanWater,
      enableMagnetism: false,
      clickEffect: false,
      icon: Icons.account_balance_rounded,
      title: 'IMPACTO DE COSTOS Y MANO DE OBRA',
      trailingWidget: GlassBadge(
        text: 'Utilidad: ${CurrencyFormatters.formatCOP(report.utilidadRealCop)}',
        color: profitColor,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'COSTO REAL FINAL / KG',
                    style: AppTypography.labelMicro.copyWith(
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${CurrencyFormatters.formatCOP(report.cpkRealFinal)} / Kg',
                    style: AppTypography.displayLarge.copyWith(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color:
                          AppColors.accentText(context, AppColors.cyanWater),
                    ),
                  ),
                ],
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _showCostDetail = !_showCostDetail),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _showCostDetail ? 'Ocultar detalle' : 'Ver detalle',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.accentText(
                            context,
                            AppColors.cyanWater,
                          ),
                        ),
                      ),
                      Icon(
                        _showCostDetail
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color:
                            AppColors.accentText(context, AppColors.cyanWater),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (report.costoTotalEstanque > 0) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 11,
                child: Row(
                  children: [
                    if (report.costoAlimento > 0)
                      Expanded(
                        flex: flexOf(report.pctAlimento),
                        child: Container(color: AppColors.greenBiomass),
                      ),
                    if (report.costoSemilla > 0)
                      Expanded(
                        flex: flexOf(report.pctSemilla),
                        child: Container(color: AppColors.cyanWater),
                      ),
                    if (report.costoManoObraTotal > 0)
                      Expanded(
                        flex: flexOf(report.pctManoObra),
                        child: Container(color: AppColors.purpleAnalytics),
                      ),
                    if (report.costoEnergiaYCapex > 0)
                      Expanded(
                        flex: flexOf(report.pctEnergiaCapex),
                        child: Container(color: AppColors.amberWarning),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                _buildLegendDot(
                  context,
                  'Alimento ${report.pctAlimento.toStringAsFixed(0)}%',
                  AppColors.greenBiomass,
                ),
                _buildLegendDot(
                  context,
                  'Semilla ${report.pctSemilla.toStringAsFixed(0)}%',
                  AppColors.cyanWater,
                ),
                _buildLegendDot(
                  context,
                  'Mano de Obra ${report.pctManoObra.toStringAsFixed(0)}%',
                  AppColors.purpleAnalytics,
                ),
                _buildLegendDot(
                  context,
                  'Energía/CAPEX ${report.pctEnergiaCapex.toStringAsFixed(0)}%',
                  AppColors.amberWarning,
                ),
              ],
            ),
          ],

          if (_showCostDetail) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.025),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  _buildCostRow(
                    context,
                    'Alimento e insumos',
                    report.costoAlimento,
                  ),
                  _buildCostRow(
                    context,
                    'Semilla / Alevinos',
                    report.costoSemilla,
                  ),
                  _buildCostRow(
                    context,
                    'Jornales directos al estanque',
                    report.costoManoObraDirecta,
                  ),
                  _buildCostRow(
                    context,
                    'Nómina y jornales prorrateados',
                    report.costoManoObraProrrateada,
                  ),
                  _buildCostRow(
                    context,
                    'Energía y depreciación CAPEX (${report.diasCultivo}d)',
                    report.costoEnergiaYCapex,
                  ),
                  const Divider(height: 14),
                  _buildCostRow(
                    context,
                    'Costo Total del Estanque',
                    report.costoTotalEstanque,
                    bold: true,
                  ),
                  _buildCostRow(
                    context,
                    report.despachosVinculadosCount > 0
                        ? 'Ingreso Real Conciliado (FishSales)'
                        : 'Ingreso Real de Venta',
                    report.ingresoRealVentaCop,
                    bold: true,
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: laborColor.withValues(alpha: isDark ? 0.10 : 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: laborColor.withValues(alpha: 0.32)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  report.hasHighLaborAlert
                      ? Icons.engineering_rounded
                      : Icons.verified_user_rounded,
                  size: 18,
                  color: AppColors.accentText(context, laborColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Impacto Mano de Obra: ${CurrencyFormatters.formatCOP(report.cpkManoObra)} / Kg (${report.pctManoObra.toStringAsFixed(1)}%)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        report.laborDiagnosticMessage,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: AppColors.textSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          GlassButton(
            key: const Key('save_pond_liquidation_btn'),
            label: 'Guardar cierre de liquidación',
            icon: const Icon(Icons.bookmark_added_rounded, size: 18),
            backgroundColor: AppColors.cyanWater,
            height: 48,
            borderRadius: 14,
            onPressed: () => _showSaveLiquidationDialog(
              context,
              report,
              batchIsStillActive:
                  selectedBatch != null && selectedBatch.estado == BatchStatus.active,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendDot(BuildContext context, String text, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary(context),
          ),
        ),
      ],
    );
  }

  Widget _buildCostRow(
    BuildContext context,
    String label,
    double amount, {
    bool bold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                color: bold
                    ? AppColors.textPrimary(context)
                    : AppColors.textSecondary(context),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            CurrencyFormatters.formatCOP(amount),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
              color: AppColors.textPrimary(context),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showSaveLiquidationDialog(
    BuildContext context,
    PondLiquidationReport report, {
    required bool batchIsStillActive,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _SaveLiquidationConfirmDialog(
        report: report,
        batchIsStillActive: batchIsStillActive,
      ),
    );

    if (saved == true && mounted) {
      ScaffoldMessenger.of(this.context).showSnackBar(
        SnackBar(
          content: Text(
            'Liquidación de ${report.pondName} guardada con éxito',
          ),
          backgroundColor: AppColors.greenBiomass,
        ),
      );
    }
  }

  Widget _buildSavedLiquidationsSection(
    BuildContext context,
    bool isDark,
    List<PondLiquidationRecord> records,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'LIQUIDACIONES GUARDADAS',
              style: AppTypography.labelMicro.copyWith(
                color: AppColors.textSecondary(context),
                letterSpacing: 1.2,
              ),
            ),
            Text(
              '${records.length} registro${records.length == 1 ? '' : 's'}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.accentText(context, AppColors.cyanWater),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: records.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final rec = records[index];
            final dateStr =
                '${rec.creadoEn.day.toString().padLeft(2, '0')}/${rec.creadoEn.month.toString().padLeft(2, '0')}/${rec.creadoEn.year}';
            return MagicBentoCard(
              seed: 120 + index,
              radius: 18,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              glowColor: rec.utilidadReal >= 0
                  ? AppColors.greenBiomass
                  : AppColors.coralAction,
              clickEffect: false,
              enableMagnetism: false,
              title: '${rec.estanqueNombre} • ${rec.especie}',
              subtitle:
                  '${rec.biomasaRealVendidaKg.toStringAsFixed(0)} Kg @ ${rec.pesoPromedioFinalG.toStringAsFixed(0)} g • FCA ${rec.fcaReal.toStringAsFixed(2)} • $dateStr',
              trailingWidget: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GlassBadge(
                    text: 'Estab. ${rec.scoreEstabilidad}%',
                    color: rec.scoreEstabilidad >= 80
                        ? AppColors.greenBiomass
                        : AppColors.amberWarning,
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 16,
                      color: isDark
                          ? Colors.white38
                          : AppColors.textTertiaryLight,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () {
                      ref
                          .read(financeProvider.notifier)
                          .deletePondLiquidation(rec.id);
                    },
                  ),
                ],
              ),
              child: Wrap(
                spacing: 14,
                runSpacing: 4,
                children: [
                  Text(
                    'Utilidad: ${CurrencyFormatters.formatCOP(rec.utilidadReal)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.accentText(
                        context,
                        rec.utilidadReal >= 0
                            ? AppColors.greenBiomass
                            : AppColors.coralAction,
                      ),
                    ),
                  ),
                  Text(
                    'CPK: ${CurrencyFormatters.formatCOP(rec.cpkRealFinal)}/Kg',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                  if (rec.despachosVinculadosCount > 0)
                    Text(
                      '${rec.despachosVinculadosCount} despacho(s) FishSales',
                      style: TextStyle(
                        fontSize: 11.5,
                        color:
                            AppColors.accentText(context, AppColors.cyanWater),
                      ),
                    ),
                  if (rec.mortalidadOcultaPeces > 0)
                    Text(
                      'Mort. oculta: ${CurrencyFormatters.formatInt(rec.mortalidadOcultaPeces)} peces',
                      style: TextStyle(
                        fontSize: 11.5,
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
}

class _SaveLiquidationConfirmDialog extends ConsumerStatefulWidget {
  final PondLiquidationReport report;
  final bool batchIsStillActive;

  const _SaveLiquidationConfirmDialog({
    required this.report,
    required this.batchIsStillActive,
  });

  @override
  ConsumerState<_SaveLiquidationConfirmDialog> createState() =>
      _SaveLiquidationConfirmDialogState();
}

class _SaveLiquidationConfirmDialogState
    extends ConsumerState<_SaveLiquidationConfirmDialog> {
  final TextEditingController _obsCtrl = TextEditingController();
  late bool _closeLotAndReleasePond;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _closeLotAndReleasePond = widget.batchIsStillActive;
  }

  @override
  void dispose() {
    _obsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final r = widget.report;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: GlassContainer(
          borderRadius: 22,
          padding: const EdgeInsets.all(20),
          blur: 24,
          opacity: isDark ? 0.18 : 0.94,
          borderColor: AppColors.cyanWater.withValues(alpha: 0.35),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Guardar Cierre de Liquidación',
                      style: AppTypography.titleOf(
                        context,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                    onPressed: _isSaving
                        ? null
                        : () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${r.pondName} • ${r.especie} (${r.biomasaRealVendidaKg.toStringAsFixed(1)} Kg @ ${r.pesoPromedioFinalG.toStringAsFixed(0)} g)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.accentText(context, AppColors.cyanWater),
                ),
              ),
              const SizedBox(height: 12),

              if (widget.batchIsStillActive) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.greenBiomass.withValues(
                      alpha: isDark ? 0.12 : 0.08,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.greenBiomass.withValues(alpha: 0.35),
                    ),
                  ),
                  child: SwitchListTile.adaptive(
                    key: const Key('switch_close_lot_on_liquidation'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeTrackColor: AppColors.greenBiomass,
                    value: _closeLotAndReleasePond,
                    onChanged: (v) =>
                        setState(() => _closeLotAndReleasePond = v),
                    title: Text(
                      'Cerrar lote definitivamente y liberar estanque',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary(context),
                      ),
                    ),
                    subtitle: Text(
                      'Pasa el lote a Cosechado (conciliando peces fantasma) y deja la piscina Disponible.',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              GlassFormField(
                label: 'NOTAS / CONCLUSIONES DEL CICLO (OPCIONAL)',
                controller: _obsCtrl,
                prefixIcon: Icons.notes_rounded,
                accentColor: AppColors.cyanWater,
                hint: 'Ej. Ajustar aireación nocturna en próximo lote...',
              ),
              const SizedBox(height: 16),
              GlassButton(
                key: const Key('confirm_save_liquidation_btn'),
                label: 'Confirmar y Guardar',
                isLoading: _isSaving,
                backgroundColor: AppColors.greenBiomass,
                height: 48,
                borderRadius: 14,
                onPressed: () async {
                  final auth = ref.read(authProvider);
                  final empresaId = auth.currentCompany?.id ??
                      auth.currentUser?.empresaId ??
                      '';
                  final unitId = auth.activeUnitId ?? '';
                  if (empresaId.isEmpty || unitId.isEmpty) return;

                  FocusScope.of(context).unfocus();
                  setState(() => _isSaving = true);

                  final record = PondLiquidationRecord(
                    id: const Uuid().v4(),
                    empresaId: empresaId,
                    unidadAcuicolaId: unitId,
                    estanqueId: r.pondId,
                    loteId: r.batchId,
                    estanqueNombre: r.pondName,
                    codigoLote: r.batchCode,
                    especie: r.especie,
                    biomasaRealVendidaKg: r.biomasaRealVendidaKg,
                    pesoArregladoTotalKg: r.pesoArregladoTotalKg,
                    mermaTotalKg: r.mermaTotalKg,
                    pesoPromedioFinalG: r.pesoPromedioFinalG,
                    precioVentaKg: r.precioVentaKg,
                    poblacionEsperada: r.poblacionEsperadaViva,
                    poblacionProbableFinal: r.poblacionProbableFinal,
                    pecesCosechadosReales: r.pecesCosechadosReales,
                    mortalidadOcultaPeces: r.mortalidadOcultaPeces,
                    perdidaAlevinoCop: r.perdidaAlevinoCop,
                    perdidaAlimentoCop: r.perdidaAlimentoCop,
                    ventaNoPercibidaCop: r.ventaNoPercibidaCop,
                    fcaReal: r.fcaReal,
                    cpkRealFinal: r.cpkRealFinal,
                    costoTotalEstanque: r.costoTotalEstanque,
                    ingresoRealVenta: r.ingresoRealVentaCop,
                    ingresosFishSalesCop: r.ingresosFishSalesCop,
                    despachosVinculadosCount: r.despachosVinculadosCount,
                    utilidadReal: r.utilidadRealCop,
                    scoreEstabilidad: r.scoreEstabilidad,
                    cerroLote: _closeLotAndReleasePond,
                    observaciones: _obsCtrl.text.trim(),
                    creadoEn: DateTime.now(),
                  );

                  final ok = await ref
                      .read(financeProvider.notifier)
                      .savePondLiquidation(record);

                  if (ok && _closeLotAndReleasePond) {
                    await ref
                        .read(pondsProvider.notifier)
                        .closeBatchFromLiquidation(
                          pondId: r.pondId,
                          batchId: r.batchId,
                        );
                  }

                  if (!context.mounted) return;
                  if (ok) {
                    Navigator.of(context).pop(true);
                  } else {
                    setState(() => _isSaving = false);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
