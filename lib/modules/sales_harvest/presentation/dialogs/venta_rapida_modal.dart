import 'dart:async' show unawaited;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:fishbit_finance/core/design_system/app_colors.dart';
import 'package:fishbit_finance/core/design_system/app_typography.dart';
import 'package:fishbit_finance/core/design_system/glass_badge.dart';
import 'package:fishbit_finance/core/design_system/glass_button.dart';
import 'package:fishbit_finance/core/design_system/glass_container.dart';
import 'package:fishbit_finance/core/design_system/glass_date_picker.dart';
import 'package:fishbit_finance/core/design_system/glass_form_field.dart';
import 'package:fishbit_finance/core/design_system/glass_select_field.dart';
import 'package:fishbit_finance/core/utils/currency_formatters.dart';
import 'package:fishbit_finance/modules/auth_tenant/domain/models/company.dart';
import 'package:fishbit_finance/modules/auth_tenant/presentation/providers/auth_provider.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/fish_batch.dart';
import 'package:fishbit_finance/modules/ponds_batches/domain/models/pond.dart';
import 'package:fishbit_finance/modules/ponds_batches/presentation/providers/ponds_provider.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/batch_sale.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/client.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/services/harvest_sale_calculator.dart';
import 'package:fishbit_finance/modules/sales_harvest/presentation/dialogs/confirmar_venta_dialog.dart';
import 'package:fishbit_finance/modules/sales_harvest/presentation/providers/sales_provider.dart';

class VentaRapidaModal extends ConsumerStatefulWidget {
  final FishBatch? initialBatch;
  final Client? initialClient;
  final bool isBottomSheet;

  const VentaRapidaModal({
    super.key,
    this.initialBatch,
    this.initialClient,
    this.isBottomSheet = false,
  });

  static Future<void> show(
    BuildContext context, {
    FishBatch? batch,
    Client? initialClient,
  }) {
    final isCompact = MediaQuery.sizeOf(context).width < 680;
    if (isCompact) {
      return showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: 0.65),
        builder: (ctx) => VentaRapidaModal(
          initialBatch: batch,
          initialClient: initialClient,
          isBottomSheet: true,
        ),
      );
    }

    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (ctx) => VentaRapidaModal(
        initialBatch: batch,
        initialClient: initialClient,
      ),
    );
  }

  @override
  ConsumerState<VentaRapidaModal> createState() => _VentaRapidaModalState();
}

class _VentaRapidaModalState extends ConsumerState<VentaRapidaModal> {
  final _formKey = GlobalKey<FormState>();

  String? _selectedBatchId;
  SalePresentation _tipoVenta = SalePresentation.vivo;
  String _baseCobro = 'peso_vivo';

  bool _isWalkInCustomer = false;
  String? _selectedClientId;
  CivilDate _fechaVenta = CivilDate.today();

  bool _esCredito = false;
  String _metodoPagoContado = 'Efectivo'; // 'Efectivo' | 'Transferencia'
  int _diasCredito = 15;

  final _clienteNombreCtrl = TextEditingController();
  final _clienteCedulaCtrl = TextEditingController();
  final _clienteTelefonoCtrl = TextEditingController();

  final _cantidadPecesCtrl = TextEditingController();
  final _pesoVivoKgCtrl = TextEditingController();
  final _pesoArregladoKgCtrl = TextEditingController();
  final _mermaPctCtrl = TextEditingController(text: '0.0');
  final _precioKgCtrl = TextEditingController();

  bool _manualFishOverride = false;
  bool _isAutoCalculating = false;
  bool _isSaving = false;
  bool _didInitializeBatch = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialBatch != null) {
      _selectedBatchId = widget.initialBatch!.id;
    }
    if (widget.initialClient != null) {
      final c = widget.initialClient!;
      _isWalkInCustomer = false;
      _selectedClientId = c.id;
      _clienteNombreCtrl.text = c.nombre;
      _clienteCedulaCtrl.text = c.cedulaNit ?? '';
      _clienteTelefonoCtrl.text = c.telefono ?? '';
    }
  }

  @override
  void dispose() {
    _clienteNombreCtrl.dispose();
    _clienteCedulaCtrl.dispose();
    _clienteTelefonoCtrl.dispose();
    _cantidadPecesCtrl.dispose();
    _pesoVivoKgCtrl.dispose();
    _pesoArregladoKgCtrl.dispose();
    _mermaPctCtrl.dispose();
    _precioKgCtrl.dispose();
    super.dispose();
  }

  double _parseDouble(String raw) {
    final cleaned = raw.trim().replaceAll(' ', '').replaceAll(',', '.');
    return double.tryParse(cleaned) ?? 0.0;
  }

  double _resolveSuggestedSpeciesPrice(String especie, Company? company) {
    if (company == null) return 10500.0;
    final raw = company.preciosMercadoEspecies[especie];
    if (raw != null) {
      final parsed =
          raw is num ? raw.toDouble() : double.tryParse(raw.toString());
      if (parsed != null && parsed > 0) return parsed;
    }
    return company.precioMercadoActualKg > 0
        ? company.precioMercadoActualKg
        : 10500.0;
  }

  void _applyBatchSelection(FishBatch batch, Company? company) {
    final suggestedPrice = _resolveSuggestedSpeciesPrice(batch.especie, company);
    setState(() {
      _selectedBatchId = batch.id;
      _manualFishOverride = false;
      _precioKgCtrl.text = CurrencyFormatters.formatCOP(suggestedPrice);
      _recalculateCleanWeight();
    });
  }

  void _applyHarvestFraction(FishBatch batch, double fraction) {
    HapticFeedback.selectionClick();
    final isFull = fraction >= 0.999;
    final targetKg = isFull
        ? batch.biomasaActualKg
        : (batch.biomasaActualKg * fraction);
    final targetFish = isFull
        ? batch.cantidadActualPeces
        : HarvestSaleCalculator.estimateFishCount(
            pesoVivoKg: targetKg,
            batchAvgWeightG: batch.pesoActualGramos,
            maxAvailableFish: batch.cantidadActualPeces,
          );

    setState(() {
      _manualFishOverride = false;
      _pesoVivoKgCtrl.text = targetKg.toStringAsFixed(1);
      _cantidadPecesCtrl.text =
          targetFish > 0 ? CurrencyFormatters.formatInt(targetFish) : '';
      _recalculateCleanWeight();
    });
  }

  void _onTipoVentaChanged(SalePresentation nueva) {
    HapticFeedback.selectionClick();
    setState(() {
      _tipoVenta = nueva;
      _mermaPctCtrl.text = nueva.defaultMermaPct.toStringAsFixed(1);
      if (nueva == SalePresentation.vivo) {
        _baseCobro = 'peso_vivo';
      }
      _recalculateCleanWeight();
    });
  }

  void _onPesoVivoChanged(FishBatch? batch) {
    if (_isAutoCalculating) return;
    _isAutoCalculating = true;

    final pesoVivo = _parseDouble(_pesoVivoKgCtrl.text);
    if (!_manualFishOverride && batch != null && pesoVivo > 0) {
      final estFish = HarvestSaleCalculator.estimateFishCount(
        pesoVivoKg: pesoVivo,
        batchAvgWeightG: batch.pesoActualGramos,
        maxAvailableFish: batch.cantidadActualPeces,
      );
      if (estFish > 0) {
        _cantidadPecesCtrl.text = CurrencyFormatters.formatInt(estFish);
      }
    } else if (pesoVivo <= 0 && !_manualFishOverride) {
      _cantidadPecesCtrl.clear();
    }

    _recalculateCleanWeightInternal(pesoVivo);
    _isAutoCalculating = false;
    setState(() {});
  }

  void _onCantidadPecesChanged(FishBatch? batch) {
    if (_isAutoCalculating) return;
    _manualFishOverride = true;
    final peces = CurrencyFormatters.parseCOP(_cantidadPecesCtrl.text).toInt();
    if (_pesoVivoKgCtrl.text.trim().isEmpty && batch != null && peces > 0) {
      _isAutoCalculating = true;
      final estKg = HarvestSaleCalculator.estimateLiveWeightKg(
        fishCount: peces,
        batchAvgWeightG: batch.pesoActualGramos,
        maxAvailableKg: batch.biomasaActualKg,
      );
      if (estKg > 0) {
        _pesoVivoKgCtrl.text = estKg.toStringAsFixed(1);
        _recalculateCleanWeightInternal(estKg);
      }
      _isAutoCalculating = false;
    }
    setState(() {});
  }

  void _recalculateCleanWeight() {
    if (_isAutoCalculating) return;
    _isAutoCalculating = true;
    _recalculateCleanWeightInternal(_parseDouble(_pesoVivoKgCtrl.text));
    _isAutoCalculating = false;
  }

  void _recalculateCleanWeightInternal(double pesoVivo) {
    final mermaPct = _parseDouble(_mermaPctCtrl.text);
    final cleanKg = HarvestSaleCalculator.computeCleanWeightKg(
      pesoVivoKg: pesoVivo,
      presentation: _tipoVenta,
      mermaPct: mermaPct,
    );
    _pesoArregladoKgCtrl.text = pesoVivo > 0 ? cleanKg.toStringAsFixed(1) : '';
  }

  void _recalculateMermaFromArreglado() {
    if (_isAutoCalculating) return;
    _isAutoCalculating = true;
    final pesoArreglado = _parseDouble(_pesoArregladoKgCtrl.text);
    final pesoVivo = _parseDouble(_pesoVivoKgCtrl.text);
    if (pesoVivo > 0 && pesoArreglado <= pesoVivo) {
      final pct = ((pesoVivo - pesoArreglado) / pesoVivo) * 100.0;
      _mermaPctCtrl.text = pct.toStringAsFixed(1);
    }
    _isAutoCalculating = false;
    setState(() {});
  }

  void _adjustPriceBy(double delta) {
    HapticFeedback.selectionClick();
    final cur = CurrencyFormatters.parseCOP(_precioKgCtrl.text);
    final next = (cur + delta).clamp(500.0, 500000.0);
    setState(() {
      _precioKgCtrl.text = CurrencyFormatters.formatCOP(next);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final authState = ref.watch(authProvider);
    final company = authState.currentCompany;
    final pondsState = ref.watch(pondsProvider);
    final salesState = ref.watch(salesProvider);

    final pondMap = {for (final p in pondsState.ponds) p.id: p};
    final activeBatches = pondsState.batches
        .where((b) =>
            b.estado == BatchStatus.active && pondMap[b.estanqueId] != null)
        .toList();

    // Auto-seleccionar el primer lote apto (preferiblemente sin retiro ICA) en la apertura inicial
    if (!_didInitializeBatch && activeBatches.isNotEmpty) {
      _didInitializeBatch = true;
      final preferred = _selectedBatchId != null
          ? activeBatches.where((b) => b.id == _selectedBatchId).firstOrNull
          : (activeBatches.where((b) => !b.enPeriodoRetiro).firstOrNull ??
              activeBatches.first);
      if (preferred != null) {
        _selectedBatchId = preferred.id;
        if (_precioKgCtrl.text.isEmpty) {
          final suggested =
              _resolveSuggestedSpeciesPrice(preferred.especie, company);
          _precioKgCtrl.text = CurrencyFormatters.formatCOP(suggested);
        }
      }
    }

    final selectedBatch =
        activeBatches.where((b) => b.id == _selectedBatchId).firstOrNull;
    final selectedPond =
        selectedBatch != null ? pondMap[selectedBatch.estanqueId] : null;

    final cantPeces =
        CurrencyFormatters.parseCOP(_cantidadPecesCtrl.text).toInt();
    final pesoVivoKg = _parseDouble(_pesoVivoKgCtrl.text);
    final pesoArregladoInputKg = _tipoVenta == SalePresentation.vivo
        ? pesoVivoKg
        : _parseDouble(_pesoArregladoKgCtrl.text);
    final precioKg = CurrencyFormatters.parseCOP(_precioKgCtrl.text);

    final eval = HarvestSaleCalculator.evaluateDraft(
      batch: selectedBatch,
      presentation: _tipoVenta,
      cantidadPeces: cantPeces,
      pesoVivoKg: pesoVivoKg,
      pesoArregladoInputKg: pesoArregladoInputKg,
      baseCobro: _baseCobro,
      precioUnitarioKg: precioKg,
      existingSales: salesState.sales,
    );

    final batchOptions = activeBatches.map((b) {
      final p = pondMap[b.estanqueId];
      final pondLabel = p != null ? '${p.sigla} • ${p.nombreLimpio}' : 'Estanque';
      return GlassSelectOption<String>(
        value: b.id,
        label: '$pondLabel • ${b.especie}',
        subtitle:
            'Lote ${b.codigoLote} • ${b.biomasaActualKg.toStringAsFixed(0)} Kg (${CurrencyFormatters.formatInt(b.cantidadActualPeces)} peces @ ${b.pesoActualGramos.toStringAsFixed(0)} g)',
        icon: b.enPeriodoRetiro ? Icons.gpp_bad_rounded : Icons.waves_rounded,
        badgeText: b.enPeriodoRetiro
            ? 'Retiro ICA (${b.diasRetiroSanitarioRestantes}d)'
            : 'Disponible',
        badgeColor:
            b.enPeriodoRetiro ? AppColors.coralAction : AppColors.greenBiomass,
      );
    }).toList();

    final clientOptions = salesState.clients.map((c) {
      return GlassSelectOption<String>(
        value: c.id,
        label: c.nombre,
        subtitle: [
          if (c.cedulaNit != null && c.cedulaNit!.isNotEmpty)
            'NIT/CC: ${c.cedulaNit}',
          if (c.telefono != null && c.telefono!.isNotEmpty) c.telefono!,
        ].join(' • '),
        icon: Icons.storefront_rounded,
      );
    }).toList();

    final bottomKeyboardInset = MediaQuery.viewInsetsOf(context).bottom;

    final content = GlassContainer(
      borderRadius: widget.isBottomSheet ? 28 : 24,
      padding: EdgeInsets.zero,
      blur: 24,
      opacity: isDark ? 0.18 : 0.96,
      tintColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      borderColor: AppColors.greenBiomass.withValues(alpha: 0.35),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Cabecera compacta y amigable
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
              child: Column(
                children: [
                  if (widget.isBottomSheet)
                    Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: AppColors.textTertiary(context)
                            .withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color:
                                  AppColors.greenBiomass.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.point_of_sale_rounded,
                              color: AppColors.accentText(
                                context,
                                AppColors.greenBiomass,
                              ),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Asistente de Cosecha y Venta',
                                style: AppTypography.titleOf(
                                  context,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Raleos parciales, cosecha total, mermas y cartera',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary(context),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          color: AppColors.textSecondary(context),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppColors.divider(context)),

            // Cuerpo desplazable por pasos claros
            Flexible(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ─── PASO 1: ORIGEN INTELIGENTE ─────────────────────────────
                    _buildStepHeader(
                      context,
                      step: '1',
                      title: 'ORIGEN DE LA COSECHA',
                      subtitle: 'Selecciona estanque y lote disponible',
                    ),
                    const SizedBox(height: 10),

                    if (activeBatches.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.amberWarning.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.amberWarning.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              color: AppColors.accentText(
                                context,
                                AppColors.amberWarning,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'No tienes lotes activos sembrados para cosechar en esta sede.',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      GlassSelectField<String>(
                        key: const Key('sale_batch_select'),
                        label: 'ESTANQUE Y LOTE A DESPACHAR',
                        placeholder: 'Buscar estanque, especie o código de lote...',
                        value: selectedBatch?.id,
                        accentColor: AppColors.cyanWater,
                        leadingIcon: Icons.pool_rounded,
                        options: batchOptions,
                        onChanged: (val) {
                          if (val == null) return;
                          final found = activeBatches
                              .where((b) => b.id == val)
                              .firstOrNull;
                          if (found != null) {
                            _applyBatchSelection(found, company);
                          }
                        },
                      ),

                      if (selectedBatch != null &&
                          selectedBatch.enPeriodoRetiro) ...[
                        const SizedBox(height: 10),
                        Container(
                          key: const Key('ica_withdrawal_block_banner'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.coralAction.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color:
                                  AppColors.coralAction.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.sanitizer_rounded,
                                color: AppColors.accentText(
                                  context,
                                  AppColors.coralAction,
                                ),
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'BLOQUEO SANITARIO ICA: Este lote tiene ${selectedBatch.diasRetiroSanitarioRestantes} día(s) restantes de retiro medicamentoso. No puede despacharse para consumo humano.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.accentText(
                                      context,
                                      AppColors.coralAction,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],

                    const SizedBox(height: 18),

                    // ─── PASO 2: CANTIDAD, PRESENTACIÓN Y PRECIO ────────────────
                    _buildStepHeader(
                      context,
                      step: '2',
                      title: 'CANTIDAD, PRESENTACIÓN Y PRECIO',
                      subtitle: selectedBatch != null
                          ? 'Stock: ${selectedBatch.biomasaActualKg.toStringAsFixed(1)} Kg • ${CurrencyFormatters.formatInt(selectedBatch.cantidadActualPeces)} peces (~${selectedBatch.pesoActualGramos.toStringAsFixed(0)} g/pez)'
                          : 'Pesaje de báscula y rendimiento',
                    ),
                    const SizedBox(height: 10),

                    // Botones táctiles >= 44dp de raleo rápido (25%, 50%, 75%, 100%)
                    if (selectedBatch != null &&
                        !selectedBatch.enPeriodoRetiro) ...[
                      Row(
                        children: [
                          _QuickFractionChip(
                            label: '25%',
                            onTap: () =>
                                _applyHarvestFraction(selectedBatch, 0.25),
                          ),
                          const SizedBox(width: 8),
                          _QuickFractionChip(
                            label: '50%',
                            onTap: () =>
                                _applyHarvestFraction(selectedBatch, 0.50),
                          ),
                          const SizedBox(width: 8),
                          _QuickFractionChip(
                            label: '75%',
                            onTap: () =>
                                _applyHarvestFraction(selectedBatch, 0.75),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: _QuickFractionChip(
                              key: const Key('harvest_100_chip'),
                              label: '100% Total',
                              highlight: true,
                              onTap: () =>
                                  _applyHarvestFraction(selectedBatch, 1.0),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Peso Vivo <-> Peces Auto-sincronizados
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: GlassFormField(
                            key: const Key('sale_live_weight_input'),
                            label: 'PESO VIVO BÁSCULA (KG)',
                            hint: 'Ej: 250.0',
                            controller: _pesoVivoKgCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            prefixIcon: Icons.scale_rounded,
                            isRequired: true,
                            accentColor: AppColors.cyanWater,
                            validator: (val) {
                              final p = _parseDouble(val ?? '');
                              if (p <= 0) return 'Ingresa Kg (> 0)';
                              if (eval.superaBiomasaDisponible &&
                                  selectedBatch != null) {
                                return 'Máx ${selectedBatch.biomasaActualKg.toStringAsFixed(1)} Kg';
                              }
                              return null;
                            },
                            onChanged: (_) => _onPesoVivoChanged(selectedBatch),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GlassFormField(
                            key: const Key('sale_fish_count_input'),
                            label: _manualFishOverride
                                ? 'PECES (CONTEO MANUAL)'
                                : 'PECES (AUTO-ESTIMADO)',
                            hint: 'Ej: 500',
                            controller: _cantidadPecesCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [IntegerThousandsFormatter()],
                            prefixIcon: Icons.set_meal_outlined,
                            isRequired: true,
                            accentColor: AppColors.cyanWater,
                            validator: (val) {
                              final n =
                                  CurrencyFormatters.parseCOP(val).toInt();
                              if (n <= 0) return 'Ingresa peces (> 0)';
                              if (eval.superaPecesDisponibles &&
                                  selectedBatch != null) {
                                return 'Máx ${selectedBatch.cantidadActualPeces}';
                              }
                              return null;
                            },
                            onChanged: (_) =>
                                _onCantidadPecesChanged(selectedBatch),
                          ),
                        ),
                      ],
                    ),

                    if (_manualFishOverride && selectedBatch != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () {
                            setState(() => _manualFishOverride = false);
                            _onPesoVivoChanged(selectedBatch);
                          },
                          icon: const Icon(Icons.sync_rounded, size: 14),
                          label: const Text(
                            'Recalcular peces según peso promedio',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),

                    const SizedBox(height: 12),

                    // Selector táctil de Presentación (>= 52dp)
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : Colors.black.withValues(alpha: 0.03),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.glassBorder(context)),
                      ),
                      child: Row(
                        children: [
                          _PresentationTab(
                            label: 'Vivo',
                            sub: '0% merma',
                            icon: Icons.waves_rounded,
                            isSelected: _tipoVenta == SalePresentation.vivo,
                            onTap: () =>
                                _onTipoVentaChanged(SalePresentation.vivo),
                          ),
                          _PresentationTab(
                            label: 'Media Tripa',
                            sub: '~10% merma',
                            icon: Icons.content_cut_rounded,
                            isSelected:
                                _tipoVenta == SalePresentation.medioEviscerado,
                            onTap: () => _onTipoVentaChanged(
                              SalePresentation.medioEviscerado,
                            ),
                          ),
                          _PresentationTab(
                            label: 'Eviscerado',
                            sub: '~16.5% merma',
                            icon: Icons.cleaning_services_rounded,
                            isSelected: _tipoVenta ==
                                SalePresentation.evisceradoCompleto,
                            onTap: () => _onTipoVentaChanged(
                              SalePresentation.evisceradoCompleto,
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (_tipoVenta != SalePresentation.vivo) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: GlassFormField(
                              label: '% MERMA VÍSCERAS',
                              hint: '10.0',
                              controller: _mermaPctCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              prefixIcon: Icons.percent_rounded,
                              accentColor: AppColors.amberWarning,
                              onChanged: (_) {
                                _recalculateCleanWeight();
                                setState(() {});
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GlassFormField(
                              label: 'PESO ARREGLADO (KG)',
                              hint: 'Ej: 225.0',
                              controller: _pesoArregladoKgCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              prefixIcon: Icons.shopping_bag_outlined,
                              accentColor: AppColors.greenBiomass,
                              onChanged: (_) => _recalculateMermaFromArreglado(),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Selector amigable de Base de Cobro
                      Row(
                        children: [
                          Expanded(
                            child: _TogglePill(
                              label: 'Cobrar s/Peso Vivo',
                              selected: _baseCobro == 'peso_vivo',
                              accent: AppColors.cyanWater,
                              onTap: () =>
                                  setState(() => _baseCobro = 'peso_vivo'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _TogglePill(
                              label: 'Cobrar s/Peso Arreglado',
                              selected: _baseCobro == 'peso_arreglado',
                              accent: AppColors.greenBiomass,
                              onTap: () =>
                                  setState(() => _baseCobro = 'peso_arreglado'),
                            ),
                          ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 12),

                    // Precio por Kg + Chips rápidos de ajuste
                    GlassFormField(
                      key: const Key('sale_price_kg_input'),
                      label: 'PRECIO DE VENTA POR KG (\$ COP)',
                      hint: 'Ej: \$ 11.000',
                      controller: _precioKgCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [CurrencyInputFormatter()],
                      prefixIcon: Icons.monetization_on_outlined,
                      isRequired: true,
                      accentColor: AppColors.greenBiomass,
                      validator: (val) {
                        if (CurrencyFormatters.parseCOP(val) <= 0) {
                          return 'Ingresa un precio válido (> \$0)';
                        }
                        return null;
                      },
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        _PriceDeltaChip(
                          label: '-500',
                          onTap: () => _adjustPriceBy(-500),
                        ),
                        const SizedBox(width: 6),
                        _PriceDeltaChip(
                          label: '+500',
                          onTap: () => _adjustPriceBy(500),
                        ),
                        const SizedBox(width: 6),
                        _PriceDeltaChip(
                          label: '+1.000',
                          onTap: () => _adjustPriceBy(1000),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // ─── PASO 3: COMPRADOR Y CONDICIÓN DE PAGO ──────────────────
                    _buildStepHeader(
                      context,
                      step: '3',
                      title: 'COMPRADOR Y FORMA DE PAGO',
                      subtitle: 'Mostrador en 1 toque o cliente con cartera',
                    ),
                    const SizedBox(height: 10),

                    // Switch amigable: Cliente Registrado vs Venta Mostrador Rápida
                    Row(
                      children: [
                        Expanded(
                          child: _TogglePill(
                            key: const Key('buyer_mode_registered'),
                            label: 'Comprador / Mayorista',
                            icon: Icons.storefront_rounded,
                            selected: !_isWalkInCustomer,
                            accent: AppColors.greenBiomass,
                            onTap: () =>
                                setState(() => _isWalkInCustomer = false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _TogglePill(
                            key: const Key('buyer_mode_walkin'),
                            label: 'Mostrador Rápido',
                            icon: Icons.flash_on_rounded,
                            selected: _isWalkInCustomer,
                            accent: AppColors.cyanWater,
                            onTap: () => setState(() {
                              _isWalkInCustomer = true;
                              _esCredito = false;
                            }),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    if (!_isWalkInCustomer) ...[
                      if (clientOptions.isNotEmpty) ...[
                        GlassSelectField<String>(
                          label: 'CARGAR COMPRADOR FRECUENTE (OPCIONAL)',
                          placeholder: 'Buscar comprador por nombre o NIT...',
                          value: _selectedClientId,
                          accentColor: AppColors.greenBiomass,
                          leadingIcon: Icons.person_search_rounded,
                          options: clientOptions,
                          onChanged: (val) {
                            if (val == null) return;
                            final matched = salesState.clients
                                .where((c) => c.id == val)
                                .firstOrNull;
                            if (matched != null) {
                              setState(() {
                                _selectedClientId = matched.id;
                                _clienteNombreCtrl.text = matched.nombre;
                                _clienteCedulaCtrl.text =
                                    matched.cedulaNit ?? '';
                                _clienteTelefonoCtrl.text =
                                    matched.telefono ?? '';
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 10),
                      ],
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 3,
                            child: GlassFormField(
                              key: const Key('buyer_name_input'),
                              label: 'NOMBRE DEL COMPRADOR',
                              hint: 'Ej: Distribuidora del Sur',
                              controller: _clienteNombreCtrl,
                              prefixIcon: Icons.person_outline_rounded,
                              isRequired: true,
                              accentColor: AppColors.greenBiomass,
                              onChanged: (_) {
                                if (_selectedClientId != null) {
                                  _selectedClientId = null;
                                }
                              },
                              validator: (v) {
                                if (_isWalkInCustomer) return null;
                                return (v == null || v.trim().isEmpty)
                                    ? 'Ingresa el comprador'
                                    : null;
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: GlassFormField(
                              key: const Key('buyer_nit_input'),
                              label: 'CÉDULA / NIT',
                              hint: 'Opcional o NIT',
                              controller: _clienteCedulaCtrl,
                              prefixIcon: Icons.badge_outlined,
                              accentColor: AppColors.greenBiomass,
                              validator: (v) {
                                if (!_isWalkInCustomer &&
                                    _esCredito &&
                                    (v == null || v.trim().isEmpty)) {
                                  return 'Requerido a crédito';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Condición de Pago (Contado vs Crédito) y Fecha
                    Row(
                      children: [
                        Expanded(
                          child: _TogglePill(
                            key: const Key('payment_mode_paid'),
                            label: 'Pagado (Contado)',
                            icon: Icons.check_circle_outline_rounded,
                            selected: !_esCredito,
                            accent: AppColors.greenBiomass,
                            onTap: () => setState(() => _esCredito = false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _TogglePill(
                            key: const Key('payment_mode_credit'),
                            label: 'Crédito / Cartera',
                            icon: Icons.schedule_rounded,
                            selected: _esCredito,
                            accent: AppColors.amberWarning,
                            onTap: () => setState(() {
                              _esCredito = true;
                              _isWalkInCustomer = false;
                            }),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    if (!_esCredito)
                      Row(
                        children: [
                          Expanded(
                            child: _TogglePill(
                              label: 'Efectivo',
                              selected: _metodoPagoContado == 'Efectivo',
                              accent: AppColors.cyanWater,
                              onTap: () => setState(
                                () => _metodoPagoContado = 'Efectivo',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _TogglePill(
                              label: 'Transferencia / Banco',
                              selected: _metodoPagoContado == 'Transferencia',
                              accent: AppColors.cyanWater,
                              onTap: () => setState(
                                () => _metodoPagoContado = 'Transferencia',
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          for (final d in const [8, 15, 30]) ...[
                            Expanded(
                              child: _TogglePill(
                                label: 'Plazo $d días',
                                selected: _diasCredito == d,
                                accent: AppColors.amberWarning,
                                onTap: () => setState(() => _diasCredito = d),
                              ),
                            ),
                            if (d != 30) const SizedBox(width: 8),
                          ],
                        ],
                      ),

                    const SizedBox(height: 10),
                    GlassDatePickerField(
                      label: 'FECHA DE COSECHA / DESPACHO',
                      accentColor: AppColors.greenBiomass,
                      initialDate: _fechaVenta,
                      onDateChanged: (d) => setState(() => _fechaVenta = d),
                    ),
                  ],
                ),
              ),
            ),

            // ─── BARRA INFERIOR FIJA: STICKY LIVE TICKET ────────────────────
            Container(
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                16 + (widget.isBottomSheet ? bottomKeyboardInset : 0),
              ),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.surfaceDarkRaised.withValues(alpha: 0.94)
                    : AppColors.surfaceLightRaised,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(24),
                ),
                border: Border(
                  top: BorderSide(color: AppColors.divider(context)),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'TOTAL A FACTURAR',
                                style: AppTypography.labelMicro.copyWith(
                                  color: AppColors.textSecondary(context),
                                ),
                              ),
                              if (eval.esCosechaTotal) ...[
                                const SizedBox(width: 6),
                                const GlassBadge(
                                  text: 'CIERRE 100%',
                                  color: AppColors.cyanWater,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            CurrencyFormatters.formatCOP(eval.ingresoBruto),
                            style: AppTypography.numberKpi.copyWith(
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                              color: AppColors.accentText(
                                context,
                                AppColors.greenBiomass,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Utilidad Neta (${eval.margenPct.toStringAsFixed(1)}%)',
                            style: AppTypography.labelMicro.copyWith(
                              color: AppColors.textSecondary(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            CurrencyFormatters.formatCOP(eval.utilidadNeta),
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                              color: AppColors.accentText(
                                context,
                                eval.utilidadNeta >= 0
                                    ? AppColors.purpleAnalytics
                                    : AppColors.coralAction,
                              ),
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          Text(
                            'CPK lote: ${CurrencyFormatters.formatCOP(eval.cpkDirectoEstabilizado)}/Kg',
                            style: TextStyle(
                              fontSize: 10,
                              color: AppColors.textSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GlassButton(
                    key: const Key('review_and_dispatch_btn'),
                    height: 50,
                    label: 'Revisar y Despachar',
                    icon: const Icon(Icons.local_shipping_rounded, size: 18),
                    backgroundColor: AppColors.greenBiomass,
                    isLoading: _isSaving,
                    onPressed: (selectedBatch == null || !eval.canSubmit)
                        ? null
                        : () => _handleSubmit(
                              selectedBatch: selectedBatch,
                              selectedPond: selectedPond,
                              eval: eval,
                            ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (widget.isBottomSheet) {
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: content,
      );
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 580,
          maxHeight: MediaQuery.sizeOf(context).height * 0.90,
        ),
        child: content,
      ),
    );
  }

  Future<void> _handleSubmit({
    required FishBatch selectedBatch,
    required Pond? selectedPond,
    required SaleDraftEvaluation eval,
  }) async {
    if (!_formKey.currentState!.validate()) return;

    final authState = ref.read(authProvider);
    final user = authState.currentUser;
    final empresaId = authState.currentCompany?.id ?? user?.empresaId;
    final unitId =
        authState.activeUnitId ?? user?.unidadAcuicolaId ?? empresaId ?? '';

    if (empresaId == null || empresaId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se encontró una empresa activa en la sesión.'),
          backgroundColor: AppColors.coralAction,
        ),
      );
      return;
    }

    final buyerName = _isWalkInCustomer
        ? (_clienteNombreCtrl.text.trim().isNotEmpty
            ? _clienteNombreCtrl.text.trim()
            : 'Cliente Mostrador')
        : _clienteNombreCtrl.text.trim();
    final buyerNit = _isWalkInCustomer ? null : _clienteCedulaCtrl.text.trim();
    final saleDate = _fechaVenta.toDateTime();
    final dueDate =
        _esCredito ? saleDate.add(Duration(days: _diasCredito)) : null;

    final previewDraft = BatchSale(
      id: const Uuid().v4(),
      empresaId: empresaId,
      unidadAcuicolaId: unitId,
      estanqueId: selectedBatch.estanqueId,
      loteId: selectedBatch.id,
      codigoLote: selectedBatch.codigoLote,
      estanqueNombre: selectedPond?.nombreLimpio ?? 'Estanque',
      clienteId: _selectedClientId,
      clienteNombre: buyerName,
      clienteCedulaNit: buyerNit,
      especie: selectedBatch.especie,
      tipoVenta: _tipoVenta,
      cantidadPeces: eval.cantidadPeces,
      pesoVivoKg: eval.pesoVivoKg,
      pesoArregladoKg: eval.pesoArregladoKg,
      mermaKg: eval.mermaKg,
      mermaPct: eval.mermaPct,
      mermaGPpe: eval.mermaGPpe,
      baseCobro: _baseCobro,
      biomasaVendidaKg: eval.pesoVivoKg,
      precioUnitarioKg: eval.precioUnitarioKg,
      ingresoBruto: eval.ingresoBruto,
      cogs: eval.cogs,
      utilidadNeta: eval.utilidadNeta,
      estadoPago: _esCredito ? 'Pendiente' : 'Pagado',
      metodoPago: _esCredito ? 'Credito' : _metodoPagoContado,
      fechaVencimientoPago: dueDate,
      fechaCobro: _esCredito ? null : DateTime.now(),
      esCosechaTotal: eval.esCosechaTotal,
      pesoPromedioG: eval.pesoPromedioG,
      porcentajeViscerasPct: eval.mermaPct,
      creadoEn: saleDate,
    );

    final confirmed = await ConfirmarVentaDialog.show(
      context,
      sale: previewDraft,
      onConfirm: () => Navigator.of(context).pop(true),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isSaving = true);

    // SAL-02 Fix: resolver o crear primero el comprador para vincular su clienteId real
    final resolvedClient =
        await ref.read(salesProvider.notifier).resolveOrCreateBuyer(
              empresaId: empresaId,
              selectedClientId: _selectedClientId,
              nombre: buyerName,
                              cedulaNit: buyerNit,
              telefono: _clienteTelefonoCtrl.text.trim(),
              isWalkInCustomer: _isWalkInCustomer,
            );

    final finalSale = resolvedClient != null
        ? previewDraft.copyWith(clienteId: resolvedClient.id)
        : previewDraft;

    final success =
        await ref.read(salesProvider.notifier).recordSale(finalSale);

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (!success) {
      final err = ref.read(salesProvider).errorMessage ??
          'Error al guardar la venta en el servidor.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err),
          backgroundColor: AppColors.coralAction,
        ),
      );
      return;
    }

    await ref.read(pondsProvider.notifier).loadPondsAndBatches();
    if (!mounted) return;

    final rootContext = Navigator.of(context, rootNavigator: true).context;
    Navigator.of(context).pop();

    if (finalSale.esCosechaTotal && rootContext.mounted) {
      unawaited(
        _showPostHarvestLiquidationPrompt(
          rootContext,
          pondId: selectedBatch.estanqueId,
          batchId: selectedBatch.id,
          pondName: selectedPond?.nombreLimpio ?? 'Estanque',
          batchCode: selectedBatch.codigoLote,
        ),
      );
    } else if (rootContext.mounted) {
      ScaffoldMessenger.of(rootContext).showSnackBar(
        SnackBar(
          content: Text(
            finalSale.isPagado
                ? 'Despacho registrado y biomasa actualizada con éxito.'
                : 'Despacho a crédito registrado en Cartera por Cobrar.',
          ),
          backgroundColor: AppColors.greenBiomass,
        ),
      );
    }
  }

  Future<void> _showPostHarvestLiquidationPrompt(
    BuildContext rootCtx, {
    required String pondId,
    required String batchId,
    required String pondName,
    required String batchCode,
  }) {
    final isDark = Theme.of(rootCtx).brightness == Brightness.dark;
    return showDialog<void>(
      context: rootCtx,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: GlassContainer(
            borderRadius: 24,
            padding: const EdgeInsets.all(22),
            blur: 24,
            opacity: isDark ? 0.20 : 0.96,
            borderColor: AppColors.cyanWater.withValues(alpha: 0.45),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.greenBiomass.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.task_alt_rounded,
                    size: 32,
                    color: AppColors.accentText(
                      dialogCtx,
                      AppColors.greenBiomass,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '¡Cosecha 100% Completada!',
                  textAlign: TextAlign.center,
                  style: AppTypography.titleOf(
                    dialogCtx,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$pondName ($batchCode) completó su cosecha comercial. ¿Deseas auditar la mortalidad oculta, el FCA real y guardar el acta en el Liquidador de Finanzas?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: AppColors.textSecondary(dialogCtx),
                  ),
                ),
                const SizedBox(height: 18),
                GlassButton(
                  key: const Key('go_to_liquidator_after_harvest_btn'),
                  height: 48,
                  label: 'Liquidar Ciclo en Finanzas',
                  icon: const Icon(Icons.fact_check_rounded, size: 18),
                  backgroundColor: AppColors.cyanWater,
                  onPressed: () {
                    Navigator.of(dialogCtx).pop();
                    rootCtx.go(
                      '/finance?tab=liquidador&pondId=$pondId&batchId=$batchId',
                    );
                  },
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: Text(
                    'Liquidar más tarde',
                    style: TextStyle(
                      color: AppColors.textSecondary(dialogCtx),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepHeader(
    BuildContext context, {
    required String step,
    required String title,
    required String subtitle,
  }) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.greenBiomass.withValues(alpha: 0.16),
            shape: BoxShape.circle,
            border: Border.all(
              color: AppColors.greenBiomass.withValues(alpha: 0.45),
            ),
          ),
          child: Text(
            step,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: AppColors.accentText(context, AppColors.greenBiomass),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTypography.labelMicro.copyWith(
                  color: AppColors.accentText(context, AppColors.greenBiomass),
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary(context),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickFractionChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool highlight;

  const _QuickFractionChip({
    super.key,
    required this.label,
    required this.onTap,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = highlight ? AppColors.greenBiomass : AppColors.cyanWater;

    Widget pill = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: highlight
              ? color.withValues(alpha: isDark ? 0.20 : 0.12)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.03)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: highlight
                ? color.withValues(alpha: 0.55)
                : AppColors.glassBorder(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: highlight
                ? AppColors.accentText(context, color)
                : AppColors.textPrimary(context),
          ),
        ),
      ),
    );

    return highlight ? pill : Expanded(child: pill);
  }
}

class _PresentationTab extends StatelessWidget {
  final String label;
  final String sub;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _PresentationTab({
    required this.label,
    required this.sub,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.greenBiomass.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: isSelected
                ? Border.all(
                    color: AppColors.greenBiomass.withValues(alpha: 0.6),
                  )
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 17,
                color: isSelected
                    ? AppColors.accentText(context, AppColors.greenBiomass)
                    : AppColors.textSecondary(context),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  color: isSelected
                      ? AppColors.textPrimary(context)
                      : AppColors.textSecondary(context),
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
              Text(
                sub,
                style: TextStyle(
                  color: isSelected
                      ? AppColors.accentText(context, AppColors.greenBiomass)
                      : AppColors.textTertiary(context),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TogglePill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _TogglePill({
    super.key,
    required this.label,
    this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: isDark ? 0.18 : 0.12)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.025)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.60)
                : AppColors.glassBorder(context),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 15,
                color: selected
                    ? AppColors.accentText(context, accent)
                    : AppColors.textSecondary(context),
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected
                      ? AppColors.accentText(context, accent)
                      : AppColors.textSecondary(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PriceDeltaChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PriceDeltaChip({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(minHeight: 34, minWidth: 52),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.glassBorder(context)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary(context),
          ),
        ),
      ),
    );
  }
}
