import 'package:flutter/material.dart';
import 'package:fishbit_finance/core/design_system/app_colors.dart';
import 'package:fishbit_finance/core/design_system/app_typography.dart';
import 'package:fishbit_finance/core/design_system/glass_badge.dart';
import 'package:fishbit_finance/core/design_system/magic_bento.dart';
import 'package:fishbit_finance/core/utils/currency_formatters.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/services/harvest_sale_calculator.dart';
import 'package:fishbit_finance/modules/sales_harvest/presentation/providers/sales_provider.dart';

class SalesKpiScorecard extends StatelessWidget {
  final SalesState? salesState;
  final SalesMetricsSummary? metrics;

  const SalesKpiScorecard({
    super.key,
    this.salesState,
    this.metrics,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final m = metrics ?? salesState?.summary ?? const SalesMetricsSummary();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 4 Pilares Comerciales en MagicBentoGrid (2x2 móvil / 4 cols desktop)
        MagicBentoGrid(
          columns: 4,
          rowHeight: 152,
          gap: 12,
          radius: 20,
          enableBorderGlow: true,
          enableSpotlight: true,
          spotlightRadius: 380,
          clickEffect: false,
          enableStars: true,
          enableMagnetism: false,
          items: [
            MagicBentoCardData(
              title: 'Total Facturado',
              icon: Icons.point_of_sale_rounded,
              glowColor: AppColors.greenBiomass,
              child: _KpiTileBody(
                value: CurrencyFormatters.formatCOP(m.totalIngresosBrutos),
                color: AppColors.accentText(context, AppColors.greenBiomass),
                caption:
                    '${m.totalDespachos} despacho${m.totalDespachos == 1 ? '' : 's'} • Prom: ${CurrencyFormatters.formatCOP(m.ticketPromedioCop)}',
              ),
            ),
            MagicBentoCardData(
              title: m.despachosPorCobrarCount > 0
                  ? 'Cartera por Cobrar'
                  : 'Recaudo Efectivo',
              icon: m.despachosPorCobrarCount > 0
                  ? Icons.schedule_send_rounded
                  : Icons.account_balance_wallet_rounded,
              glowColor: m.despachosPorCobrarCount > 0
                  ? AppColors.amberWarning
                  : AppColors.cyanWater,
              child: _KpiTileBody(
                value: CurrencyFormatters.formatCOP(
                  m.despachosPorCobrarCount > 0
                      ? m.totalPorCobrarCop
                      : m.totalRecaudadoCop,
                ),
                color: AppColors.accentText(
                  context,
                  m.despachosPorCobrarCount > 0
                      ? AppColors.amberWarning
                      : AppColors.cyanWater,
                ),
                caption: m.despachosPorCobrarCount > 0
                    ? '${m.despachosPorCobrarCount} pendiente(s) • Caja: ${CurrencyFormatters.formatCOP(m.totalRecaudadoCop)}'
                    : '100% recaudado en caja/bancos',
              ),
            ),
            MagicBentoCardData(
              title: 'Utilidad Comercial',
              icon: Icons.trending_up_rounded,
              glowColor: AppColors.purpleAnalytics,
              child: _KpiTileBody(
                value: CurrencyFormatters.formatCOP(m.totalUtilidadNeta),
                color: AppColors.accentText(context, AppColors.purpleAnalytics),
                caption:
                    'Margen ${m.margenNetoPromedioPct.toStringAsFixed(1)}% • COGS: ${CurrencyFormatters.formatCOP(m.totalCogs)}',
              ),
            ),
            MagicBentoCardData(
              title: 'Rendimiento Canal',
              icon: Icons.scale_rounded,
              glowColor: AppColors.cyanWater,
              child: _KpiTileBody(
                value: CurrencyFormatters.formatKg(m.totalBiomasaVivaKg),
                color: AppColors.accentText(context, AppColors.cyanWater),
                caption:
                    'Arreglado: ${m.totalPesoArregladoKg.toStringAsFixed(0)} Kg • Merma ${m.mermaPromedioPct.toStringAsFixed(1)}%',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Franja Zootécnica de Rendimiento y Mermas
        MagicBentoCard(
          seed: 67,
          radius: 20,
          glowColor: AppColors.cyanWater,
          clickEffect: false,
          enableMagnetism: false,
          icon: Icons.pie_chart_outline_rounded,
          title: 'BALANCE DE BIOMASA Y MERMA DE PROCESO',
          trailingWidget: GlassBadge(
            text: m.precioPromedioVivoKg > 0
                ? 'Prom: ${CurrencyFormatters.formatCOP(m.precioPromedioVivoKg)}/Kg vivo'
                : 'Sin despachos',
            color: AppColors.greenBiomass,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _MetricColumn(
                label: 'PESO VIVO',
                value: CurrencyFormatters.formatKg(m.totalBiomasaVivaKg),
                color: AppColors.accentText(context, AppColors.cyanWater),
                icon: Icons.waves_rounded,
              ),
              _MetricDivider(isDark: isDark),
              _MetricColumn(
                label: 'ENTREGADO',
                value: CurrencyFormatters.formatKg(m.totalPesoArregladoKg),
                color: AppColors.accentText(context, AppColors.greenBiomass),
                icon: Icons.shopping_bag_outlined,
              ),
              _MetricDivider(isDark: isDark),
              _MetricColumn(
                label: 'MERMA TOTAL',
                value: '${m.totalMermaKg.toStringAsFixed(1)} Kg',
                subtitle: '(${m.mermaPromedioPct.toStringAsFixed(1)}%)',
                color: AppColors.accentText(context, AppColors.amberWarning),
                icon: Icons.content_cut_rounded,
              ),
              _MetricDivider(isDark: isDark),
              _MetricColumn(
                label: 'PECES',
                value: CurrencyFormatters.formatInt(m.totalPecesVendidos),
                color: AppColors.textPrimary(context),
                icon: Icons.set_meal_rounded,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _KpiTileBody extends StatelessWidget {
  final String value;
  final Color color;
  final String caption;

  const _KpiTileBody({
    required this.value,
    required this.color,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: AppTypography.numberKpi.copyWith(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 19,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10.5,
            color: AppColors.textSecondary(context),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _MetricColumn extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final Color color;
  final IconData icon;

  const _MetricColumn({
    required this.label,
    required this.value,
    this.subtitle,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  style: AppTypography.labelMicro.copyWith(
                    color: AppColors.textSecondary(context),
                    fontSize: 9.5,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.w900,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: AppTypography.labelMicro.copyWith(
                color: color.withValues(alpha: 0.85),
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricDivider extends StatelessWidget {
  final bool isDark;
  const _MetricDivider({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 32,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: isDark ? Colors.white.withValues(alpha: 0.1) : AppColors.glassBorderLight,
    );
  }
}
