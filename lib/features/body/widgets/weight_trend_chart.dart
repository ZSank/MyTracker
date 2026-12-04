import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:junk_food_tracker/features/body/models/body_trend.dart';

/// Weight history: faded raw weigh-ins with a smoothed trend line on top.
class WeightTrendChart extends StatelessWidget {
  const WeightTrendChart({super.key, required this.trend});

  final BodyTrend trend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final points = trend.points;
    if (points.length < 2) return const SizedBox.shrink();

    final rawSpots = [
      for (var index = 0; index < points.length; index++)
        FlSpot(index.toDouble(), points[index].weightKg),
    ];
    final trendSpots = [
      for (var index = 0; index < points.length; index++)
        FlSpot(index.toDouble(), points[index].smoothedKg),
    ];

    final values = [
      ...points.map((point) => point.weightKg),
      ...points.map((point) => point.smoothedKg),
    ];
    var minY = values.reduce((a, b) => a < b ? a : b);
    var maxY = values.reduce((a, b) => a > b ? a : b);
    if (maxY - minY < 2) {
      minY -= 1;
      maxY += 1;
    } else {
      minY -= 0.5;
      maxY += 0.5;
    }
    final interval = ((maxY - minY) / 4).clamp(0.5, 20.0);

    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final dateFormat = DateFormat('MMM d');
    final labelIndices = <int>{0, points.length ~/ 2, points.length - 1};

    return SizedBox(
      height: 230,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: (points.length - 1).toDouble(),
          minY: minY,
          maxY: maxY,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: interval,
            getDrawingHorizontalLine: (value) => FlLine(
              color: colors.outlineVariant.withValues(alpha: 0.4),
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 42,
                interval: interval,
                getTitlesWidget: (value, meta) => SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: Text(value.toStringAsFixed(1), style: labelStyle),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 28,
                interval: 1,
                getTitlesWidget: (value, meta) {
                  final index = value.round();
                  if (index < 0 ||
                      index >= points.length ||
                      !labelIndices.contains(index)) {
                    return const SizedBox.shrink();
                  }
                  return SideTitleWidget(
                    meta: meta,
                    space: 6,
                    child: Text(
                      dateFormat.format(points[index].date),
                      style: labelStyle,
                    ),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => colors.inverseSurface,
              tooltipBorderRadius: BorderRadius.circular(10),
              tooltipPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipItems: (spots) => [
                for (final spot in spots)
                  LineTooltipItem(
                    spot.barIndex == 0
                        ? '${spot.y.toStringAsFixed(1)} kg'
                        : 'Trend ${spot.y.toStringAsFixed(1)} kg',
                    theme.textTheme.bodySmall?.copyWith(
                          color: colors.onInverseSurface,
                          fontWeight: FontWeight.w600,
                        ) ??
                        TextStyle(color: colors.onInverseSurface),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: rawSpots,
              isCurved: false,
              barWidth: 1,
              color: colors.primary.withValues(alpha: 0.35),
              dotData: FlDotData(
                show: points.length <= 120,
                getDotPainter: (spot, percent, bar, index) =>
                    FlDotCirclePainter(
                      radius: 2.2,
                      color: colors.primary.withValues(alpha: 0.5),
                      strokeWidth: 0,
                    ),
              ),
            ),
            LineChartBarData(
              spots: trendSpots,
              isCurved: true,
              curveSmoothness: 0.2,
              barWidth: 3,
              color: colors.primary,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                color: colors.primary.withValues(alpha: 0.08),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
