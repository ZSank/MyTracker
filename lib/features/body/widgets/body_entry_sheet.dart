import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:junk_food_tracker/core/state/tracker_state.dart';
import 'package:junk_food_tracker/core/utils/date_key.dart';
import 'package:junk_food_tracker/features/body/models/body_entry.dart';
import 'package:junk_food_tracker/shared/utils/formatters.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

/// Opens the form used to log or edit a weigh-in.
Future<bool?> showBodyEntrySheet(BuildContext context, {BodyEntry? entry}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => BodyEntrySheet(entry: entry),
  );
}

class BodyEntrySheet extends StatefulWidget {
  const BodyEntrySheet({super.key, this.entry});

  final BodyEntry? entry;

  @override
  State<BodyEntrySheet> createState() => _BodyEntrySheetState();
}

class _BodyEntrySheetState extends State<BodyEntrySheet> {
  static const Uuid _uuid = Uuid();
  static final DateFormat _dateFormat = DateFormat.yMMMEd();

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _weightController;
  late final TextEditingController _bodyFatController;
  late final TextEditingController _waistController;
  late final TextEditingController _chestController;
  late final TextEditingController _armsController;
  late final TextEditingController _noteController;
  late DateTime _date;
  bool _saving = false;

  bool get _isEditing => widget.entry != null;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    final today = dateOnly(DateTime.now());
    final entryDate = entry == null ? today : dateOnly(entry.timestamp);
    _date = entryDate.isAfter(today) ? today : entryDate;

    _weightController = TextEditingController(
      text: _fieldText(entry?.weightKg),
    );
    _bodyFatController = TextEditingController(
      text: _fieldText(entry?.bodyFatPercent),
    );
    _waistController = TextEditingController(text: _fieldText(entry?.waistCm));
    _chestController = TextEditingController(text: _fieldText(entry?.chestCm));
    _armsController = TextEditingController(text: _fieldText(entry?.armsCm));
    _noteController = TextEditingController(text: entry?.note ?? '');
  }

  @override
  void dispose() {
    _weightController.dispose();
    _bodyFatController.dispose();
    _waistController.dispose();
    _chestController.dispose();
    _armsController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: today,
      helpText: 'Weigh-in date',
    );
    if (picked != null) setState(() => _date = dateOnly(picked));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final state = context.read<TrackerState>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);

    try {
      final note = _noteController.text.trim();
      final entry = BodyEntry(
        id: widget.entry?.id ?? _uuid.v4(),
        timestamp: DateTime(_date.year, _date.month, _date.day, 12),
        weightKg: _parseNumber(_weightController.text)!,
        bodyFatPercent: _parseNumber(_bodyFatController.text),
        waistCm: _parseNumber(_waistController.text),
        chestCm: _parseNumber(_chestController.text),
        armsCm: _parseNumber(_armsController.text),
        note: note.isEmpty ? null : note,
      );

      await state.saveBodyEntry(entry, previous: widget.entry);

      if (!mounted) return;
      navigator.pop(true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Weigh-in saved.'),
          duration: Duration(seconds: 1),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not save this weigh-in.\n$error')),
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
        title: const Text('Delete weigh-in?'),
        content: Text(
          'Remove ${formatWeightKg(entry.weightKg)} from '
          '${_dateFormat.format(entry.timestamp)}?',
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
      await state.deleteBodyEntry(entry);
      if (!mounted) return;
      navigator.pop(true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Weigh-in removed.'),
          duration: Duration(seconds: 1),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not remove this weigh-in.\n$error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isEditing ? 'Edit Weigh-in' : 'Log Weigh-in',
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
                  'One entry per day. Weight is stored in kilograms and '
                  'measurements in centimetres.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: const Key('body-date-button'),
                    leading: const Icon(Icons.event_rounded),
                    title: const Text('Date'),
                    subtitle: Text(_dateFormat.format(_date)),
                    trailing: const Icon(Icons.edit_calendar_rounded),
                    onTap: _saving ? null : _pickDate,
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('body-weight-field'),
                  controller: _weightController,
                  autofocus: !_isEditing,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Weight',
                    hintText: 'e.g. 72.4',
                    prefixIcon: Icon(Icons.monitor_weight_rounded),
                    suffixText: 'kg',
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateWeight,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('body-fat-field'),
                  controller: _bodyFatController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Body fat (optional)',
                    hintText: 'e.g. 18.5',
                    prefixIcon: Icon(Icons.percent_rounded),
                    suffixText: '%',
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateBodyFat,
                ),
                const SizedBox(height: 20),
                Text(
                  'Measurements (optional)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('body-waist-field'),
                        controller: _waistController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Waist',
                          suffixText: 'cm',
                          border: OutlineInputBorder(),
                        ),
                        validator: _validateMeasurement,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        key: const Key('body-chest-field'),
                        controller: _chestController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Chest',
                          suffixText: 'cm',
                          border: OutlineInputBorder(),
                        ),
                        validator: _validateMeasurement,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('body-arms-field'),
                  controller: _armsController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Arms',
                    suffixText: 'cm',
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateMeasurement,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('body-note-field'),
                  controller: _noteController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 2,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _save(),
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    hintText: 'e.g. Morning, after bathroom',
                    prefixIcon: Icon(Icons.notes_rounded),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const Key('save-body-button'),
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
                        : 'Save Weigh-in',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
                if (_isEditing) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    key: const Key('delete-body-button'),
                    onPressed: _saving ? null : _delete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Delete weigh-in'),
                    style: TextButton.styleFrom(foregroundColor: colors.error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _validateWeight(String? value) {
    final parsed = double.tryParse(value?.trim() ?? '');
    if (parsed == null || parsed <= 0) return 'Enter your weight';
    if (parsed > 500) return 'Enter a weight under 500 kg';
    return null;
  }

  String? _validateBodyFat(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final parsed = double.tryParse(text);
    if (parsed == null) return 'Enter a number';
    if (parsed < 0 || parsed > 100) return 'Use 0–100%';
    return null;
  }

  String? _validateMeasurement(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final parsed = double.tryParse(text);
    if (parsed == null) return 'Enter a number';
    if (parsed <= 0 || parsed > 500) return 'Use a positive value';
    return null;
  }

  static String _fieldText(double? value) {
    if (value == null) return '';
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toString();
  }

  static double? _parseNumber(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final value = double.tryParse(trimmed);
    if (value == null) return null;
    return double.parse(value.toStringAsFixed(2));
  }
}
