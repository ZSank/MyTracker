import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:junk_food_tracker/core/state/tracker_state.dart';
import 'package:junk_food_tracker/core/utils/date_key.dart';
import 'package:junk_food_tracker/features/sleep/models/sleep_entry.dart';
import 'package:junk_food_tracker/features/sleep/models/sleep_trend.dart';
import 'package:junk_food_tracker/features/sleep/widgets/sleep_duration_chart.dart';
import 'package:junk_food_tracker/features/sleep/widgets/sleep_entry_sheet.dart';
import 'package:junk_food_tracker/shared/utils/formatters.dart';
import 'package:junk_food_tracker/shared/utils/json_clipboard.dart';
import 'package:provider/provider.dart';

final DateFormat _entryDateFormat = DateFormat('EEE, MMM d, y');
final DateFormat _nightDateFormat = DateFormat('EEE, MMM d');

class SleepScreen extends StatefulWidget {
  const SleepScreen({super.key});

  @override
  State<SleepScreen> createState() => _SleepScreenState();
}

class _SleepScreenState extends State<SleepScreen> {
  static const int _goalHours = 8;

  int _rangeNights = 7;
  SleepTrend _trend = SleepTrend.fromEntries(const <SleepEntry>[]);
  List<SleepEntry> _entries = const <SleepEntry>[];
  SleepEntry? _lastKnownEntry;
  double? _changeFromPreviousAverage;
  bool _loading = true;
  String? _error;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    final state = context.read<TrackerState>();
    final end = dateOnly(DateTime.now());
    final start = DateTime(end.year, end.month, end.day - (_rangeNights - 1));

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Load one extra week so the "vs 7-night average" comparison has a full
      // window even when the selected range itself is only seven nights.
      final comparisonStart = DateTime(start.year, start.month, start.day - 7);
      await state.ensureSleepRangeLoaded(comparisonStart, end);
      final entries = state.sleepEntriesInRange(start, end);
      final trend = SleepTrend.fromEntries(entries);
      final comparisonTrend = SleepTrend.fromEntries(
        state.sleepEntriesInRange(comparisonStart, end),
      );

      if (!mounted || token != _loadToken) return;
      setState(() {
        _entries = entries;
        _trend = trend;
        _lastKnownEntry = state.latestSleepEntry;
        _changeFromPreviousAverage = comparisonTrend.changeFromPreviousAverage(
          7,
        );
        _loading = false;
      });
    } catch (error) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _error = 'Could not load your sleep logs.\n$error';
        _loading = false;
      });
    }
  }

  void _selectRange(int nights) {
    if (nights == _rangeNights) return;
    setState(() {
      _rangeNights = nights;
      _loading = true;
    });
    _load();
  }

  Future<void> _addEntry() async {
    final today = DateTime.now();
    final existing = context.read<TrackerState>().sleepEntriesForDate(today);
    await _openEntry(entry: existing.isEmpty ? null : existing.first);
  }

  Future<void> _openEntry({SleepEntry? entry}) async {
    final saved = await showSleepEntrySheet(context, entry: entry);
    if (saved == true && mounted) await _load();
  }

  void _export() {
    copyJsonToClipboard(context, {
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'rangeNights': _rangeNights,
      'entries': [for (final entry in _entries) entry.toJson()],
    }, message: 'Copied sleep logs as JSON.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sleep'),
        actions: [
          IconButton(
            key: const Key('export-sleep-json'),
            tooltip: 'Export JSON',
            onPressed: _entries.isEmpty ? null : _export,
            icon: const Icon(Icons.copy_all_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add-sleep-entry-button'),
        onPressed: _addEntry,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Log sleep'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _SleepErrorView(message: _error!, onRetry: _load)
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                _LatestSleepCard(
                  trend: _trend,
                  rangeNights: _rangeNights,
                  lastKnownEntry: _lastKnownEntry,
                  changeFromPreviousAverage: _changeFromPreviousAverage,
                ),
                const SizedBox(height: 16),
                SegmentedButton<int>(
                  key: const Key('sleep-range-selector'),
                  segments: const [
                    ButtonSegment(value: 7, label: Text('7 nights')),
                    ButtonSegment(value: 30, label: Text('30 nights')),
                    ButtonSegment(value: 90, label: Text('90 nights')),
                  ],
                  selected: {_rangeNights},
                  showSelectedIcon: false,
                  expandedInsets: EdgeInsets.zero,
                  onSelectionChanged: (selection) =>
                      _selectRange(selection.first),
                ),
                if (!_trend.isEmpty) ...[
                  const SizedBox(height: 16),
                  _SleepStatsCard(trend: _trend),
                ],
                const SizedBox(height: 16),
                _SleepChartCard(trend: _trend, goalHours: _goalHours),
                if (_trend.nights.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text(
                          'History',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        _nightCount(_trend.nights.length),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final entry in _entries.reversed)
                    _SleepEntryTile(
                      entry: entry,
                      onTap: () => _openEntry(entry: entry),
                    ),
                ],
              ],
            ),
    );
  }
}

class _LatestSleepCard extends StatelessWidget {
  const _LatestSleepCard({
    required this.trend,
    required this.rangeNights,
    this.lastKnownEntry,
    this.changeFromPreviousAverage,
  });

  final SleepTrend trend;
  final int rangeNights;
  final SleepEntry? lastKnownEntry;

  /// Latest duration minus the previous 7-night average, in minutes.
  final double? changeFromPreviousAverage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final latest = trend.latest;

    if (latest == null) {
      final older = lastKnownEntry;
      final hasOlder = older != null;

      return Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
          child: Column(
            children: [
              Icon(Icons.bedtime_rounded, size: 40, color: colors.primary),
              const SizedBox(height: 12),
              Text(
                hasOlder
                    ? 'No sleep logged in the last $rangeNights nights'
                    : 'No sleep logged yet',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                hasOlder
                    ? 'Your last log was '
                          '${_entryDateFormat.format(older.wakeTime)}. '
                          'Try a longer range.'
                    : 'Log a night to start seeing your sleep pattern.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final change = changeFromPreviousAverage;
    final isToday = isSameDate(latest.date, DateTime.now());
    final quality = latest.quality;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isToday ? 'Last night' : 'Latest night',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.onTertiaryContainer.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                _nightDateFormat.format(latest.date),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onTertiaryContainer.withValues(alpha: 0.8),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            formatSleepDuration(latest.duration),
            style: theme.textTheme.displaySmall?.copyWith(
              color: colors.onTertiaryContainer,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${formatClockTime(latest.bedtime)} → '
            '${formatClockTime(latest.wakeTime)}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onTertiaryContainer.withValues(alpha: 0.85),
              fontWeight: FontWeight.w600,
            ),
          ),
          if (quality != null) ...[
            const SizedBox(height: 10),
            _QualityStars(quality: quality, color: colors.onTertiaryContainer),
          ],
          if (change != null) ...[
            const SizedBox(height: 12),
            _SleepChangeChip(change: change),
          ],
        ],
      ),
    );
  }
}

class _SleepChangeChip extends StatelessWidget {
  const _SleepChangeChip({required this.change});

  /// Latest duration minus the previous 7-night average, in minutes.
  final double change;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final icon = change > 15
        ? Icons.trending_up_rounded
        : change < -15
        ? Icons.trending_down_rounded
        : Icons.trending_flat_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: colors.onTertiaryContainer),
          const SizedBox(width: 6),
          Text(
            '${formatSignedMinutes(change)} vs 7-night average',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onTertiaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SleepStatsCard extends StatelessWidget {
  const _SleepStatsCard({required this.trend});

  final SleepTrend trend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final average = trend.averageDurationMinutes;
    final bedtime = trend.bedtimeStats;
    final quality = trend.averageQuality;

    final stats = <_SleepStat>[
      if (average != null)
        _SleepStat(
          icon: Icons.schedule_rounded,
          label: 'Average',
          value: formatSleepMinutes(average),
        ),
      if (bedtime != null)
        _SleepStat(
          icon: Icons.bedtime_rounded,
          label: 'Bedtime',
          value: formatClockTimeMinutes(bedtime.meanMinutes),
        ),
      if (bedtime != null && trend.nights.length >= 2)
        _SleepStat(
          icon: Icons.linear_scale_rounded,
          label: 'Consistency',
          value: '±${bedtime.spreadMinutes.round()}m',
        ),
      if (quality != null)
        _SleepStat(
          icon: Icons.star_rounded,
          label: 'Quality',
          value: '${quality.toStringAsFixed(1)} / 5',
        ),
    ];

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Range summary',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final stat in stats)
                  _SleepStatTile(stat: stat, colors: colors),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _SleepStat {
  const _SleepStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;
}

class _SleepStatTile extends StatelessWidget {
  const _SleepStatTile({required this.stat, required this.colors});

  final _SleepStat stat;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      constraints: const BoxConstraints(minWidth: 120),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(stat.icon, size: 14, color: colors.onSurfaceVariant),
              const SizedBox(width: 4),
              Text(
                stat.label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            stat.value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SleepChartCard extends StatelessWidget {
  const _SleepChartCard({required this.trend, required this.goalHours});

  final SleepTrend trend;
  final int goalHours;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sleep duration',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Bars are nightly sleep; the dashed line is your '
              '${goalHours}h goal.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (trend.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'No sleep in this range to chart.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else if (trend.nights.length < 2)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'Log one more night to see your trend.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              SleepDurationChart(trend: trend, goalHours: goalHours.toDouble()),
          ],
        ),
      ),
    );
  }
}

class _SleepEntryTile extends StatelessWidget {
  const _SleepEntryTile({required this.entry, required this.onTap});

  final SleepEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final quality = entry.quality;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ListTile(
          key: ValueKey('sleep-entry-${entry.id}'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 6,
          ),
          leading: CircleAvatar(
            backgroundColor: colors.tertiaryContainer,
            child: Icon(
              Icons.bedtime_rounded,
              size: 20,
              color: colors.onTertiaryContainer,
            ),
          ),
          title: Text(
            formatSleepDuration(entry.duration),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 2),
              Text(
                '${_nightDateFormat.format(entry.wakeTime)} · '
                '${formatClockTime(entry.bedtime)} → '
                '${formatClockTime(entry.wakeTime)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (quality != null)
                Text(
                  '$quality/5 stars',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              if (entry.note != null && entry.note!.trim().isNotEmpty)
                Text(
                  entry.note!.trim(),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _QualityStars extends StatelessWidget {
  const _QualityStars({required this.quality, required this.color});

  final int quality;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var star = 1; star <= 5; star++)
          Icon(
            star <= quality ? Icons.star_rounded : Icons.star_outline_rounded,
            size: 18,
            color: color,
          ),
      ],
    );
  }
}

class _SleepErrorView extends StatelessWidget {
  const _SleepErrorView({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, size: 40, color: colors.error),
            const SizedBox(height: 12),
            Text(
              'Could not load sleep logs',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('sleep-retry-button'),
              onPressed: () {
                onRetry();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

String _nightCount(int count) => count == 1 ? '1 night' : '$count nights';
