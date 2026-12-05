import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:fishbit_finance/core/design_system/app_colors.dart';
import 'package:fishbit_finance/core/design_system/magic_bento.dart';
import 'package:fishbit_finance/core/utils/currency_formatters.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/batch_sale.dart';

enum ChartMetricType { ingresos, biomasa, precioKg }

class SalesTrendsChart extends StatefulWidget {
  final List<BatchSale> sales;

  const SalesTrendsChart({
    super.key,
    required this.sales,
  });

  @override
  State<SalesTrendsChart> createState() => _SalesTrendsChartState();
}

class _SalesTrendsChartState extends State<SalesTrendsChart> {
  ChartMetricType _selectedMetric = ChartMetricType.ingresos;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeSales = widget.sales.where((s) => !s.anulada).toList();

    if (activeSales.isEmpty) {
      return const SizedBox.shrink();
    }

    final sortedSales = [...activeSales]
      ..sort((a, b) => a.creadoEn.compareTo(b.creadoEn));
    final displaySales = sortedSales.length > 8
        ? sortedSales.sublist(sortedSales.length - 8)
        : sortedSales;

    final spots = <FlSpot>[];
    double maxY = 0;

    for (int i = 0; i < displaySales.length; i++) {
      final s = displaySales[i];
      final val = switch (_selectedMetric) {
        ChartMetricType.ingresos => s.ingresoBruto,
        ChartMetricType.biomasa => s.effectivePesoVivoKg,
        ChartMetricType.precioKg => s.precioUnitarioKg,
      };
      spots.add(FlSpot(i.toDouble(), val));
      if (val > maxY) maxY = val;
    }

    if (maxY <= 0) maxY = 100;

    final activeColor = switch (_selectedMetric) {
      ChartMetricType.ingresos => AppColors.greenBiomass,
      ChartMetricType.biomasa => AppColors.cyanWater,
      ChartMetricType.precioKg => AppColors.purpleAnalytics,
    };

    return MagicBentoCard(
      seed: 73,
      radius: 20,
      glowColor: activeColor,
      clickEffect: false,
      enableMagnetism: false,
      icon: Icons.show_chart_rounded,
      title: 'CURVA COMERCIAL DE DESPACHOS',
      trailingWidget: Container(
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.glassBorder(context)),
        ),
        padding: const EdgeInsets.all(2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MetricTabButton(
              title: '\$ COP',
              isSelected: _selectedMetric == ChartMetricType.ingresos,
              activeColor: AppColors.greenBiomass,
              onTap: () =>
                  setState(() => _selectedMetric = ChartMetricType.ingresos),
            ),
            _MetricTabButton(
              title: 'Kg',
              isSelected: _selectedMetric == ChartMetricType.biomasa,
              activeColor: AppColors.cyanWater,
              onTap: () =>
                  setState(() => _selectedMetric = ChartMetricType.biomasa),
            ),
            _MetricTabButton(
              title: '\$/Kg',
              isSelected: _selectedMetric == ChartMetricType.precioKg,
              activeColor: AppColors.purpleAnalytics,
              onTap: () =>
                  setState(() => _selectedMetric = ChartMetricType.precioKg),
            ),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            switch (_selectedMetric) {
              ChartMetricType.ingresos =>
                'Facturación bruta en los últimos despachos comerciales',
              ChartMetricType.biomasa =>
                'Volumen cosechado en kilogramos vivos por despacho',
              ChartMetricType.precioKg =>
                'Evolución del precio pactado por kilogramo',
            },
            style: TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 168,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: (displaySales.length - 1) > 0
                    ? (displaySales.length - 1).toDouble()
                    : 1.0,
                minY: 0,
                maxY: maxY * 1.25,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval:
                      (maxY * 1.25) / 4 > 0 ? (maxY * 1.25) / 4 : 1,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: AppColors.divider(context),
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 48,
                      interval: (maxY * 1.25) / 3 > 0 ? (maxY * 1.25) / 3 : 1,
                      getTitlesWidget: (value, meta) {
                        if (value == 0) return const SizedBox.shrink();
                        final text = switch (_selectedMetric) {
                          ChartMetricType.ingresos => value >= 1000000
                              ? '${(value / 1000000).toStringAsFixed(1)}M'
                              : '${(value / 1000).toStringAsFixed(0)}k',
                          ChartMetricType.biomasa => '${value.toInt()} Kg',
                          ChartMetricType.precioKg =>
                            '\$${(value / 1000).toStringAsFixed(1)}k',
                        };
                        return Text(
                          text,
                          style: TextStyle(
                            color: AppColors.textSecondary(context),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index < 0 || index >= displaySales.length) {
                          return const SizedBox.shrink();
                        }
                        final s = displaySales[index];
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '${s.creadoEn.day}/${s.creadoEn.month}',
                            style: TextStyle(
                              color: AppColors.textSecondary(context),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineTouchData: LineTouchData(
                  handleBuiltInTouches: true,
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final index = spot.x.toInt();
                        final sale = displaySales[index];
                        final valStr = switch (_selectedMetric) {
                          ChartMetricType.ingresos =>
                            CurrencyFormatters.formatCOP(spot.y),
                          ChartMetricType.biomasa =>
                            CurrencyFormatters.formatKg(spot.y),
                          ChartMetricType.precioKg =>
                            '${CurrencyFormatters.formatCOP(spot.y)}/Kg',
                        };
                        return LineTooltipItem(
                          '${sale.clienteNombre}\n$valStr\n${sale.especie}',
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    curveSmoothness: 0.32,
                    color: activeColor,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, barData, index) {
                        return FlDotCirclePainter(
                          radius: 3.5,
                          color: isDark ? AppColors.surfaceDark : Colors.white,
                          strokeWidth: 2.2,
                          strokeColor: activeColor,
                        );
                      },
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          activeColor.withValues(alpha: 0.28),
                          activeColor.withValues(alpha: 0.0),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTabButton extends StatelessWidget {
  final String title;
  final bool isSelected;
  final Color activeColor;
  final VoidCallback onTap;

  const _MetricTabButton({
    required this.title,
    required this.isSelected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minHeight: 34, minWidth: 44),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: isSelected
              ? Border.all(color: activeColor.withValues(alpha: 0.55))
              : null,
        ),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: isSelected
                ? AppColors.accentText(context, activeColor)
                : AppColors.textSecondary(context),
          ),
        ),
      ),
    );
  }
}
