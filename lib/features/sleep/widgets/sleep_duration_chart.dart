import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:junk_food_tracker/features/sleep/models/sleep_trend.dart';
import 'package:junk_food_tracker/shared/utils/formatters.dart';

/// Nightly sleep durations as bars, with a goal line and range average.
class SleepDurationChart extends StatelessWidget {
  const SleepDurationChart({
    super.key,
    required this.trend,
    this.goalHours = 8,
  });

  final SleepTrend trend;
  final double goalHours;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final nights = trend.nights;
    final averageMinutes = trend.averageDurationMinutes;

    final peakHours = nights.fold<double>(
      goalHours,
      (peak, night) => math.max(peak, night.hours),
    );
    final maxY = math.max(10.0, (peakHours + 1).ceilToDouble());
    const interval = 2.0;

    final axisStyle = theme.textTheme.labelSmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final lineLabelStyle = theme.textTheme.labelSmall?.copyWith(
      color: colors.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );
    final labelIndices = nights.length <= 7
        ? <int>{for (var index = 0; index < nights.length; index++) index}
        : <int>{0, nights.length ~/ 2, nights.length - 1};

    return LayoutBuilder(
      builder: (context, constraints) {
        final slotWidth = (constraints.maxWidth - 40) / nights.length;
        final barWidth = (slotWidth * 0.58).clamp(3.0, 18.0);

        return SizedBox(
          height: 230,
          child: BarChart(
            BarChartData(
              minY: 0,
              maxY: maxY,
              alignment: BarChartAlignment.spaceAround,
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => colors.inverseSurface,
                  tooltipBorderRadius: BorderRadius.circular(10),
                  tooltipPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    final night = nights[group.x];
                    final quality = night.quality;
                    return BarTooltipItem(
                      '${formatSleepDuration(night.duration)}\n'
                      '${DateFormat('EEE, MMM d').format(night.date)}'
                      '${quality == null ? '' : '\n$quality/5 stars'}',
                      theme.textTheme.bodySmall?.copyWith(
                            color: colors.onInverseSurface,
                            fontWeight: FontWeight.w600,
                          ) ??
                          TextStyle(color: colors.onInverseSurface),
                    );
                  },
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
                    reservedSize: 40,
                    interval: interval,
                    getTitlesWidget: (value, meta) {
                      if (value < 0 || value > maxY + 0.01) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        space: 6,
                        child: Text('${value.toInt()}h', style: axisStyle),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 26,
                    interval: 1,
                    getTitlesWidget: (value, meta) {
                      final index = value.round();
                      if (index < 0 ||
                          index >= nights.length ||
                          !labelIndices.contains(index)) {
                        return const SizedBox.shrink();
                      }
                      final date = nights[index].date;
                      return SideTitleWidget(
                        meta: meta,
                        space: 6,
                        child: Text(
                          nights.length <= 7
                              ? DateFormat('E').format(date)
                              : DateFormat('MMM d').format(date),
                          style: axisStyle,
                        ),
                      );
                    },
                  ),
                ),
              ),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: interval,
                getDrawingHorizontalLine: (value) => FlLine(
                  color: colors.outlineVariant.withValues(alpha: 0.5),
                  strokeWidth: 1,
                ),
              ),
              borderData: FlBorderData(show: false),
              extraLinesData: ExtraLinesData(
                horizontalLines: [
                  HorizontalLine(
                    y: goalHours,
                    color: colors.tertiary,
                    strokeWidth: 1.5,
                    dashArray: const [6, 4],
                    label: HorizontalLineLabel(
                      show: true,
                      alignment: Alignment.topRight,
                      padding: const EdgeInsets.only(right: 4),
                      style: lineLabelStyle?.copyWith(color: colors.tertiary),
                      labelResolver: (_) => 'Goal',
                    ),
                  ),
                  if (averageMinutes != null)
                    HorizontalLine(
                      y: averageMinutes / 60,
                      color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                      strokeWidth: 1,
                      dashArray: const [2, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.bottomRight,
                        padding: const EdgeInsets.only(right: 4),
                        style: lineLabelStyle,
                        labelResolver: (_) => 'Avg',
                      ),
                    ),
                ],
              ),
              barGroups: [
                for (var index = 0; index < nights.length; index++)
                  BarChartGroupData(
                    x: index,
                    barRods: [
                      BarChartRodData(
                        toY: nights[index].hours,
                        width: barWidth,
                        color: nights[index].hours >= goalHours
                            ? colors.primary
                            : colors.primary.withValues(alpha: 0.55),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            duration: const Duration(milliseconds: 350),
          ),
        );
      },
    );
  }
}
