import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:junk_food_tracker/core/state/tracker_state.dart';
import 'package:junk_food_tracker/core/utils/date_key.dart';
import 'package:junk_food_tracker/features/body/models/body_entry.dart';
import 'package:junk_food_tracker/features/body/models/body_trend.dart';
import 'package:junk_food_tracker/features/body/widgets/body_entry_sheet.dart';
import 'package:junk_food_tracker/features/body/widgets/weight_trend_chart.dart';
import 'package:junk_food_tracker/shared/utils/formatters.dart';
import 'package:junk_food_tracker/shared/utils/json_clipboard.dart';
import 'package:provider/provider.dart';

final DateFormat _entryDateFormat = DateFormat('EEE, MMM d, y');
final DateFormat _shortDateFormat = DateFormat('MMM d');

class BodyScreen extends StatefulWidget {
  const BodyScreen({super.key});

  @override
  State<BodyScreen> createState() => _BodyScreenState();
}

class _BodyScreenState extends State<BodyScreen> {
  int _rangeDays = 30;
  BodyTrend _trend = BodyTrend.fromEntries(const <BodyEntry>[]);
  BodyEntry? _lastKnownEntry;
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
    final start = DateTime(end.year, end.month, end.day - (_rangeDays - 1));

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await state.ensureBodyRangeLoaded(start, end);
      final trend = BodyTrend.fromEntries(state.bodyEntriesInRange(start, end));

      if (!mounted || token != _loadToken) return;
      setState(() {
        _trend = trend;
        _lastKnownEntry = state.latestBodyEntry;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _error = 'Could not load your weigh-ins.\n$error';
        _loading = false;
      });
    }
  }

  void _selectRange(int days) {
    if (days == _rangeDays) return;
    setState(() {
      _rangeDays = days;
      _loading = true;
    });
    _load();
  }

  Future<void> _addEntry() async {
    final today = DateTime.now();
    final existing = context.read<TrackerState>().bodyEntriesForDate(today);
    await _openEntry(entry: existing.isEmpty ? null : existing.first);
  }

  Future<void> _openEntry({BodyEntry? entry}) async {
    final saved = await showBodyEntrySheet(context, entry: entry);
    if (saved == true && mounted) await _load();
  }

  void _export() {
    copyJsonToClipboard(context, {
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'rangeDays': _rangeDays,
      'entries': [for (final entry in _trend.entries) entry.toJson()],
    }, message: 'Copied body measurements as JSON.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Weight & Body'),
        actions: [
          IconButton(
            key: const Key('export-body-json'),
            tooltip: 'Export JSON',
            onPressed: _trend.points.isEmpty ? null : _export,
            icon: const Icon(Icons.copy_all_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add-body-entry-button'),
        onPressed: _addEntry,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Log weight'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _BodyErrorView(message: _error!, onRetry: _load)
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                _LatestWeightCard(
                  trend: _trend,
                  rangeDays: _rangeDays,
                  lastKnownEntry: _lastKnownEntry,
                ),
                const SizedBox(height: 16),
                SegmentedButton<int>(
                  key: const Key('body-range-selector'),
                  segments: const [
                    ButtonSegment(value: 30, label: Text('30 days')),
                    ButtonSegment(value: 90, label: Text('90 days')),
                    ButtonSegment(value: 365, label: Text('1 year')),
                  ],
                  selected: {_rangeDays},
                  showSelectedIcon: false,
                  expandedInsets: EdgeInsets.zero,
                  onSelectionChanged: (selection) =>
                      _selectRange(selection.first),
                ),
                const SizedBox(height: 16),
                _TrendCard(trend: _trend),
                if (_trend.entries.isNotEmpty) ...[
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
                        _weighInCount(_trend.entries.length),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final entry in _trend.entries.reversed)
                    _BodyEntryTile(
                      entry: entry,
                      onTap: () => _openEntry(entry: entry),
                    ),
                ],
              ],
            ),
    );
  }
}

class _LatestWeightCard extends StatelessWidget {
  const _LatestWeightCard({
    required this.trend,
    required this.rangeDays,
    this.lastKnownEntry,
  });

  final BodyTrend trend;
  final int rangeDays;
  final BodyEntry? lastKnownEntry;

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
              Icon(
                Icons.monitor_weight_rounded,
                size: 40,
                color: colors.primary,
              ),
              const SizedBox(height: 12),
              Text(
                hasOlder
                    ? 'No weigh-ins in the last '
                          '${rangeDays == 365 ? 'year' : '$rangeDays days'}'
                    : 'No weigh-ins yet',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                hasOlder
                    ? 'Your last weigh-in was '
                          '${_entryDateFormat.format(older.timestamp)}. '
                          'Try a longer range.'
                    : 'Log your weight to start tracking your trend.',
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

    final rangeChange = trend.changeOverDays(rangeDays);
    final change = rangeChange ?? trend.changeSinceFirst;
    final changeLabel = rangeChange != null
        ? 'over ${_rangeLabel(rangeDays)}'
        : trend.points.length >= 2
        ? 'since ${_shortDateFormat.format(trend.points.first.date)}'
        : null;
    final bodyFat = trend.latestBodyFatPercent;
    final measurements = <String>[
      if (trend.latestWaistCm != null)
        'Waist ${formatCentimeters(trend.latestWaistCm!)}',
      if (trend.latestChestCm != null)
        'Chest ${formatCentimeters(trend.latestChestCm!)}',
      if (trend.latestArmsCm != null)
        'Arms ${formatCentimeters(trend.latestArmsCm!)}',
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Current weight',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.onPrimaryContainer.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (bodyFat != null)
                _Pill(
                  text: 'Body fat ${formatBodyFatPercent(bodyFat)}',
                  background: colors.secondaryContainer,
                  foreground: colors.onSecondaryContainer,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            formatWeightKg(latest.weightKg),
            style: theme.textTheme.displaySmall?.copyWith(
              color: colors.onPrimaryContainer,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Trend ${formatWeightKg(latest.smoothedKg)} · '
            '${_weighInCount(trend.points.length)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onPrimaryContainer.withValues(alpha: 0.8),
              fontWeight: FontWeight.w600,
            ),
          ),
          if (change != null && changeLabel != null) ...[
            const SizedBox(height: 12),
            _ChangeChip(change: change, label: changeLabel),
          ],
          if (measurements.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final measurement in measurements)
                  _Pill(
                    text: measurement,
                    background: colors.surface.withValues(alpha: 0.55),
                    foreground: colors.onPrimaryContainer,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ChangeChip extends StatelessWidget {
  const _ChangeChip({required this.change, required this.label});

  final double change;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final icon = change > 0.05
        ? Icons.trending_up_rounded
        : change < -0.05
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
          Icon(icon, size: 18, color: colors.onPrimaryContainer),
          const SizedBox(width: 6),
          Text(
            '${formatSignedKg(change)} $label',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onPrimaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.trend});

  final BodyTrend trend;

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
              'Weight trend',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'The smooth line filters out daily water-weight noise.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (trend.points.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'No weigh-ins in this range to chart.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else if (trend.points.length < 2)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'Log one more weigh-in to see a trend.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              WeightTrendChart(trend: trend),
          ],
        ),
      ),
    );
  }
}

class _BodyEntryTile extends StatelessWidget {
  const _BodyEntryTile({required this.entry, required this.onTap});

  final BodyEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final details = <String>[
      _entryDateFormat.format(entry.timestamp),
      if (entry.bodyFatPercent != null)
        'Body fat ${formatBodyFatPercent(entry.bodyFatPercent!)}',
    ];
    final measurements = <String>[
      if (entry.waistCm != null) 'Waist ${formatCentimeters(entry.waistCm!)}',
      if (entry.chestCm != null) 'Chest ${formatCentimeters(entry.chestCm!)}',
      if (entry.armsCm != null) 'Arms ${formatCentimeters(entry.armsCm!)}',
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ListTile(
          key: ValueKey('body-entry-${entry.id}'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 6,
          ),
          leading: CircleAvatar(
            backgroundColor: colors.primaryContainer,
            child: Icon(
              Icons.monitor_weight_rounded,
              size: 20,
              color: colors.onPrimaryContainer,
            ),
          ),
          title: Text(
            formatWeightKg(entry.weightKg),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 2),
              Text(
                details.join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (measurements.isNotEmpty)
                Text(
                  measurements.join(' · '),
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

class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.background,
    required this.foreground,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _BodyErrorView extends StatelessWidget {
  const _BodyErrorView({required this.message, required this.onRetry});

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
              'Could not load weigh-ins',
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
              key: const Key('body-retry-button'),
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

String _rangeLabel(int days) => days == 365 ? '1 year' : '$days days';

String _weighInCount(int count) =>
    count == 1 ? '1 weigh-in' : '$count weigh-ins';
