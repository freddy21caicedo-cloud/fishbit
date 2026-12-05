import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fishbit_finance/core/design_system/app_colors.dart';
import 'package:fishbit_finance/core/design_system/app_typography.dart';
import 'package:fishbit_finance/core/design_system/glass_badge.dart';
import 'package:fishbit_finance/core/design_system/glass_button.dart';
import 'package:fishbit_finance/core/design_system/glass_container.dart';
import 'package:fishbit_finance/core/utils/currency_formatters.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/batch_sale.dart';

/// Comprobante de Despacho Acuícola: sirve tanto para confirmar antes de guardar
/// como para consultar/compartir la remisión de una venta ya registrada.
class ConfirmarVentaDialog extends StatelessWidget {
  final BatchSale sale;
  final VoidCallback? onConfirm;
  final VoidCallback? onOpenLiquidator;
  final bool isLoading;
  final bool isReadOnlyReceipt;

  const ConfirmarVentaDialog({
    super.key,
    required this.sale,
    this.onConfirm,
    this.onOpenLiquidator,
    this.isLoading = false,
    this.isReadOnlyReceipt = false,
  });

  static Future<bool?> show(
    BuildContext context, {
    required BatchSale sale,
    VoidCallback? onConfirm,
    VoidCallback? onOpenLiquidator,
    bool isLoading = false,
    bool isReadOnlyReceipt = false,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: !isLoading,
      barrierColor: Colors.black.withValues(alpha: 0.68),
      builder: (_) => ConfirmarVentaDialog(
        sale: sale,
        onConfirm: onConfirm,
        onOpenLiquidator: onOpenLiquidator,
        isLoading: isLoading,
        isReadOnlyReceipt: isReadOnlyReceipt,
      ),
    );
  }

  String _buildShareableText() {
    final dateStr =
        '${sale.creadoEn.day.toString().padLeft(2, '0')}/${sale.creadoEn.month.toString().padLeft(2, '0')}/${sale.creadoEn.year}';
    final lines = <String>[
      'REMISIÓN DE DESPACHO • FISHBIT SALES',
      'Fecha: $dateStr',
      'Comprador: ${sale.clienteNombre}',
      if (sale.clienteCedulaNit != null && sale.clienteCedulaNit!.isNotEmpty)
        'NIT/CC: ${sale.clienteCedulaNit}',
      'Origen: ${sale.estanqueNombre} • Lote ${sale.codigoLote} (${sale.especie})',
      'Presentación: ${sale.tipoVenta.label}',
      if (sale.cantidadPeces > 0)
        'Cantidad: ${CurrencyFormatters.formatInt(sale.cantidadPeces)} peces',
      'Peso vivo: ${sale.effectivePesoVivoKg.toStringAsFixed(1)} Kg',
      if (sale.tipoVenta != SalePresentation.vivo) ...[
        'Merma proceso: -${sale.mermaKg.toStringAsFixed(1)} Kg (${sale.mermaPct.toStringAsFixed(1)}%)',
        'Peso arreglado: ${sale.effectivePesoArregladoKg.toStringAsFixed(1)} Kg',
      ],
      'Precio/Kg: ${CurrencyFormatters.formatCOP(sale.precioUnitarioKg)} (${sale.baseCobro == 'peso_arreglado' ? 's/arreglado' : 's/vivo'})',
      'TOTAL FACTURADO: ${CurrencyFormatters.formatCOP(sale.ingresoBruto)}',
      'Estado: ${sale.anulada ? 'ANULADA' : '${sale.estadoPago} (${sale.metodoPago})'}',
    ];
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusColor = sale.anulada
        ? AppColors.coralAction
        : (sale.isPagado ? AppColors.greenBiomass : AppColors.amberWarning);

    return Center(
      child: SingleChildScrollView(
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: GlassContainer(
              borderRadius: 26,
              padding: const EdgeInsets.all(22),
              blur: 24,
              opacity: isDark ? 0.18 : 0.96,
              borderColor: statusColor.withValues(alpha: 0.40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                isReadOnlyReceipt
                                    ? Icons.receipt_long_rounded
                                    : Icons.verified_rounded,
                                color: AppColors.accentText(
                                  context,
                                  statusColor,
                                ),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isReadOnlyReceipt
                                        ? 'Remisión de Despacho'
                                        : 'Confirmar Venta y Cosecha',
                                    style: AppTypography.titleOf(
                                      context,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    isReadOnlyReceipt
                                        ? 'Trazabilidad comercial y biológica del lote'
                                        : 'Verifica kilos, merma y forma de pago antes de asentar',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!isLoading)
                        IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            color: AppColors.textSecondary(context),
                          ),
                          onPressed: () => Navigator.of(context).pop(false),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Tarjeta Recibo / Remisión adaptable a Claro y Oscuro
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.surfaceDarkRaised.withValues(alpha: 0.88)
                          : AppColors.surfaceLightRaised,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppColors.glassBorder(context),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            GlassBadge(
                              text: sale.anulada
                                  ? 'ANULADA'
                                  : (sale.isPagado
                                      ? 'PAGADO • ${sale.metodoPago.toUpperCase()}'
                                      : 'CRÉDITO • POR COBRAR'),
                              color: statusColor,
                            ),
                            if (sale.esCosechaTotal)
                              const GlassBadge(
                                text: 'COSECHA TOTAL 100%',
                                color: AppColors.cyanWater,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _RowDetail(
                          label: 'Comprador:',
                          value: sale.clienteNombre,
                          bold: true,
                        ),
                        if (sale.clienteCedulaNit != null &&
                            sale.clienteCedulaNit!.isNotEmpty)
                          _RowDetail(
                            label: 'Cédula / NIT:',
                            value: sale.clienteCedulaNit!,
                          ),
                        _RowDetail(
                          label: 'Fecha despacho:',
                          value:
                              '${sale.creadoEn.day.toString().padLeft(2, '0')}/${sale.creadoEn.month.toString().padLeft(2, '0')}/${sale.creadoEn.year}',
                        ),
                        if (sale.isPendienteCobro &&
                            sale.fechaVencimientoPago != null)
                          _RowDetail(
                            label: 'Vencimiento crédito:',
                            value:
                                '${sale.fechaVencimientoPago!.day.toString().padLeft(2, '0')}/${sale.fechaVencimientoPago!.month.toString().padLeft(2, '0')}/${sale.fechaVencimientoPago!.year}',
                            valueColor: AppColors.accentText(
                              context,
                              AppColors.amberWarning,
                            ),
                            bold: true,
                          ),
                        Divider(color: AppColors.divider(context), height: 18),

                        _RowDetail(
                          label: 'Estanque origen:',
                          value: sale.estanqueNombre,
                        ),
                        _RowDetail(
                          label: 'Lote / Especie:',
                          value: '${sale.codigoLote} (${sale.especie})',
                        ),
                        _RowDetail(
                          label: 'Presentación:',
                          value: sale.tipoVenta.label,
                          valueColor: AppColors.accentText(
                            context,
                            AppColors.cyanWater,
                          ),
                          bold: true,
                        ),
                        Divider(color: AppColors.divider(context), height: 18),

                        if (sale.cantidadPeces > 0)
                          _RowDetail(
                            label: 'Cantidad peces:',
                            value:
                                '${CurrencyFormatters.formatInt(sale.cantidadPeces)} unidades',
                          ),
                        _RowDetail(
                          label: 'Peso Vivo Cosechado:',
                          value:
                              '${sale.effectivePesoVivoKg.toStringAsFixed(1)} Kg',
                          bold: true,
                        ),
                        if (sale.tipoVenta != SalePresentation.vivo) ...[
                          _RowDetail(
                            label: 'Merma de proceso:',
                            value:
                                '- ${sale.mermaKg.toStringAsFixed(1)} Kg (${sale.mermaPct.toStringAsFixed(1)}%)',
                            valueColor: AppColors.accentText(
                              context,
                              AppColors.amberWarning,
                            ),
                            bold: true,
                          ),
                          if (sale.mermaGPpe > 0)
                            _RowDetail(
                              label: 'Merma por pez:',
                              value: '~${sale.mermaGPpe.toStringAsFixed(0)} g/pez',
                            ),
                          _RowDetail(
                            label: 'Peso Arreglado Final:',
                            value:
                                '${sale.effectivePesoArregladoKg.toStringAsFixed(1)} Kg',
                            valueColor: AppColors.accentText(
                              context,
                              AppColors.greenBiomass,
                            ),
                            bold: true,
                          ),
                        ],
                        Divider(color: AppColors.divider(context), height: 18),

                        _RowDetail(
                          label: 'Precio pactado:',
                          value:
                              '${CurrencyFormatters.formatCOP(sale.precioUnitarioKg)} (${sale.baseCobro == 'peso_arreglado' ? 's/peso arreglado' : 's/peso vivo'})',
                        ),
                        _RowDetail(
                          label: 'Costo Lote (COGS directo):',
                          value: '- ${CurrencyFormatters.formatCOP(sale.cogs)}',
                          valueColor: AppColors.accentText(
                            context,
                            AppColors.coralAction,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.greenBiomass.withValues(
                              alpha: isDark ? 0.14 : 0.10,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color:
                                  AppColors.greenBiomass.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'TOTAL FACTURADO:',
                                    style: TextStyle(
                                      color: AppColors.textPrimary(context),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Text(
                                    CurrencyFormatters.formatCOP(
                                      sale.ingresoBruto,
                                    ),
                                    style: AppTypography.numberKpi.copyWith(
                                      color: AppColors.accentText(
                                        context,
                                        AppColors.greenBiomass,
                                      ),
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Utilidad Comercial Lote:',
                                    style: TextStyle(
                                      color: AppColors.textSecondary(context),
                                      fontSize: 11,
                                    ),
                                  ),
                                  Text(
                                    '${CurrencyFormatters.formatCOP(sale.utilidadNeta)} (${sale.margenNetoPct.toStringAsFixed(1)}% mg)',
                                    style: TextStyle(
                                      color: AppColors.accentText(
                                        context,
                                        AppColors.purpleAnalytics,
                                      ),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (sale.anulada && sale.motivoAnulacion != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Motivo de anulación: ${sale.motivoAnulacion}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.accentText(
                                context,
                                AppColors.coralAction,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  if (isReadOnlyReceipt)
                    Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 48,
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor:
                                        AppColors.textPrimary(context),
                                    side: BorderSide(
                                      color: AppColors.glassBorder(context),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    'Copiar Remisión',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: _buildShareableText()),
                                    );
                                    if (!context.mounted) return;
                                    Navigator.of(context).pop();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Remisión copiada al portapapeles lista para enviar.',
                                        ),
                                        backgroundColor: AppColors.greenBiomass,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            if (onOpenLiquidator != null) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: GlassButton(
                                  height: 48,
                                  borderRadius: 14,
                                  label: 'Liquidar Lote',
                                  icon: const Icon(
                                    Icons.fact_check_rounded,
                                    size: 16,
                                  ),
                                  backgroundColor: AppColors.cyanWater,
                                  onPressed: () {
                                    Navigator.of(context).pop();
                                    onOpenLiquidator!();
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 50,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor:
                                    AppColors.textSecondary(context),
                                side: BorderSide(
                                  color: AppColors.glassBorder(context),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              onPressed: isLoading
                                  ? null
                                  : () => Navigator.of(context).pop(false),
                              child: const Text(
                                'Editar',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: GlassButton(
                            key: const Key('confirm_dispatch_sale_btn'),
                            height: 50,
                            label: 'Confirmar y Despachar',
                            backgroundColor: AppColors.greenBiomass,
                            isLoading: isLoading,
                            onPressed: onConfirm,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RowDetail extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  const _RowDetail({
    required this.label,
    required this.value,
    this.valueColor,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: AppColors.textSecondary(context),
              fontSize: 12,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: valueColor ?? AppColors.textPrimary(context),
                fontSize: 12.5,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
