import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:junk_food_tracker/core/state/tracker_state.dart';
import 'package:junk_food_tracker/core/utils/date_key.dart';
import 'package:junk_food_tracker/features/sleep/models/sleep_entry.dart';
import 'package:junk_food_tracker/shared/utils/formatters.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

/// Opens the form used to log or edit a night's sleep.
Future<bool?> showSleepEntrySheet(BuildContext context, {SleepEntry? entry}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => SleepEntrySheet(entry: entry),
  );
}

class SleepEntrySheet extends StatefulWidget {
  const SleepEntrySheet({super.key, this.entry});

  final SleepEntry? entry;

  @override
  State<SleepEntrySheet> createState() => _SleepEntrySheetState();
}

class _SleepEntrySheetState extends State<SleepEntrySheet> {
  static const Uuid _uuid = Uuid();
  static final DateFormat _dateFormat = DateFormat.yMMMEd();
  static const Duration _minimumSleep = Duration(minutes: 30);
  static const Duration _maximumSleep = Duration(hours: 24);

  late final TextEditingController _noteController;
  late DateTime _date;
  late TimeOfDay _bedtime;
  late TimeOfDay _wakeTime;
  int? _quality;
  bool _saving = false;
  bool _showDurationError = false;

  bool get _isEditing => widget.entry != null;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    final today = dateOnly(DateTime.now());
    final entryDate = entry == null ? today : dateOnly(entry.wakeTime);
    _date = entryDate.isAfter(today) ? today : entryDate;
    _bedtime = entry == null
        ? const TimeOfDay(hour: 23, minute: 0)
        : TimeOfDay.fromDateTime(entry.bedtime);
    _wakeTime = entry == null
        ? const TimeOfDay(hour: 7, minute: 0)
        : TimeOfDay.fromDateTime(entry.wakeTime);
    _quality = entry?.quality;
    _noteController = TextEditingController(text: entry?.note ?? '');
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  /// Wake-up instant on the selected date.
  DateTime get _wakeDateTime => DateTime(
    _date.year,
    _date.month,
    _date.day,
    _wakeTime.hour,
    _wakeTime.minute,
  );

  /// Bedtime instant. A bedtime later than the wake time belongs to the
  /// previous evening, which is how overnight sleep is entered.
  DateTime get _bedDateTime {
    final sameDay = DateTime(
      _date.year,
      _date.month,
      _date.day,
      _bedtime.hour,
      _bedtime.minute,
    );
    if (sameDay.isAfter(_wakeDateTime)) {
      return DateTime(
        _date.year,
        _date.month,
        _date.day - 1,
        _bedtime.hour,
        _bedtime.minute,
      );
    }
    return sameDay;
  }

  Duration get _duration => _wakeDateTime.difference(_bedDateTime);

  bool get _durationValid =>
      _duration >= _minimumSleep && _duration <= _maximumSleep;

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: today,
      helpText: 'Wake-up date',
    );
    if (picked != null) setState(() => _date = dateOnly(picked));
  }

  Future<void> _pickBedtime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _bedtime,
      helpText: 'Bedtime',
    );
    if (picked != null) setState(() => _bedtime = picked);
  }

  Future<void> _pickWakeTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _wakeTime,
      helpText: 'Wake-up time',
    );
    if (picked != null) setState(() => _wakeTime = picked);
  }

  Future<void> _save() async {
    if (!_durationValid) {
      setState(() => _showDurationError = true);
      return;
    }

    final state = context.read<TrackerState>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);

    try {
      final note = _noteController.text.trim();
      final entry = SleepEntry(
        id: widget.entry?.id ?? _uuid.v4(),
        bedtime: _bedDateTime,
        wakeTime: _wakeDateTime,
        quality: _quality,
        note: note.isEmpty ? null : note,
      );

      await state.saveSleepEntry(entry, previous: widget.entry);

      if (!mounted) return;
      navigator.pop(true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Sleep saved.'),
          duration: Duration(seconds: 1),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not save this sleep log.\n$error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final entry = widget.entry;
    if (entry == null || _saving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete sleep log?'),
        content: Text(
          'Remove the ${formatSleepDuration(entry.duration)} sleep from '
          '${_dateFormat.format(entry.wakeTime)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final state = context.read<TrackerState>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);

    try {
      await state.deleteSleepEntry(entry);
      if (!mounted) return;
      navigator.pop(true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Sleep log removed.'),
          duration: Duration(seconds: 1),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not remove this sleep log.\n$error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final durationColor = _showDurationError && !_durationValid
        ? colors.error
        : colors.onSurfaceVariant;

    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEditing ? 'Edit Sleep' : 'Log Sleep',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'A night belongs to the morning you woke up, so a 2 a.m. '
                'bedtime is still logged under today.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  key: const Key('sleep-date-button'),
                  leading: const Icon(Icons.event_rounded),
                  title: const Text('Wake-up date'),
                  subtitle: Text(_dateFormat.format(_date)),
                  trailing: const Icon(Icons.edit_calendar_rounded),
                  onTap: _saving ? null : _pickDate,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _TimeTile(
                      key: const Key('sleep-bedtime-button'),
                      icon: Icons.bedtime_rounded,
                      label: 'Bedtime',
                      time: _bedtime,
                      onTap: _saving ? null : _pickBedtime,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _TimeTile(
                      key: const Key('sleep-wake-button'),
                      icon: Icons.wb_sunny_rounded,
                      label: 'Wake up',
                      time: _wakeTime,
                      onTap: _saving ? null : _pickWakeTime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 20,
                      color: durationColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _durationValid
                            ? 'Sleep duration: ${formatSleepDuration(_duration)}'
                            : 'Choose a sleep between 30 minutes and 24 hours',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: durationColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Quality',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    _quality == null ? 'Optional' : '$_quality of 5',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  for (var star = 1; star <= 5; star++)
                    IconButton(
                      key: Key('sleep-quality-$star'),
                      tooltip: star == 1 ? '1 star' : '$star stars',
                      onPressed: _saving
                          ? null
                          : () => setState(
                              () => _quality = _quality == star ? null : star,
                            ),
                      icon: Icon(
                        star <= (_quality ?? 0)
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                      ),
                      color: star <= (_quality ?? 0)
                          ? colors.tertiary
                          : colors.onSurfaceVariant,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('sleep-note-field'),
                controller: _noteController,
                enabled: !_saving,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 2,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'e.g. Woke once, warm room',
                  prefixIcon: Icon(Icons.notes_rounded),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const Key('save-sleep-button'),
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(
                  _saving
                      ? 'Saving...'
                      : _isEditing
                      ? 'Save Changes'
                      : 'Save Sleep',
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
              if (_isEditing) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  key: const Key('delete-sleep-button'),
                  onPressed: _saving ? null : _delete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Delete sleep log'),
                  style: TextButton.styleFrom(foregroundColor: colors.error),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TimeTile extends StatelessWidget {
  const _TimeTile({
    super.key,
    required this.icon,
    required this.label,
    required this.time,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final TimeOfDay time;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 16, color: colors.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                time.format(context),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
