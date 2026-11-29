import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:material_ui/material_ui.dart';

import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/date_time_fields.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// TAS-395: HR adds a full session for a delegate who could not record one
/// (e.g. a new phone waiting for approval), so payroll does not count the
/// day absent. The server callable `hrAddManualAttendance` checks the role,
/// the company, the time and the day, and writes the session + audit.

abstract final class HrManualAttendanceTexts {
  static const String button = 'إضافة حضور يدوي';
  static const String title = 'إضافة حضور يدوي';
  static const String save = 'إضافة الحضور';
  static const String date = 'اليوم';
  static const String checkIn = 'وقت الحضور';
  static const String checkOut = 'وقت الانصراف';
  static const String branch = 'الفرع';
  static const String noBranch = 'بدون فرع';
  static const String reason = 'السبب';
  static const String notes = 'ملاحظة (اختياري)';
  static const String pickTime = 'اختر الوقت';
  static const String hint =
      'الأوقات بتوقيت القاهرة. تُحسب الجلسة حضورًا عاديًا في الرواتب، وتظهر بعلامة «يدوي» مع السبب. '
      'إذا كان للمندوب حضور في هذا اليوم، فعدّل الجلسة الموجودة بدلًا من إضافة جلسة جديدة. '
      'الحضور اليدوي لليوم الحالي يمنع المندوب من تسجيل حضور آخر في الفرع نفسه اليوم.';
  static const String needDate = 'اختر اليوم';
  static const String needTimes = 'اختر وقت الحضور ووقت الانصراف';
  static const String outBeforeIn = 'يجب أن يكون وقت الانصراف بعد وقت الحضور';
  static const String future = 'لا يمكن إضافة حضور لوقت لم يأتِ بعد';
  static const String needReason = 'اختر السبب';
  static const String added = 'تمت إضافة الحضور اليدوي';
  static const String failed = 'تعذّرت إضافة الحضور. حاول مرة أخرى.';
  static const String label = 'يدوي';
}

/// Ready reasons; the first one is the case the feature is for.
const List<String> kManualAttendanceReasons = [
  'جهاز جديد بانتظار الموافقة',
  'مشكلة في التطبيق أو الهاتف',
  'عمل خارج الفرع بتكليف',
  'سبب آخر',
];

/// Who sees the button: HR, the company supervisor (= company admin) and the
/// super admin. The server checks again (and the company).
bool mayAddManualAttendance(Delegate? viewer) => switch (viewer?.role) {
  UserRole.hr || UserRole.admin || UserRole.superAdmin => true,
  _ => false,
};

/// The request the dialog builds. Times are a calendar day and clock times
/// in Cairo time: the server builds the instants in Africa/Cairo, so an HR
/// browser on another time zone cannot shift the session (review 28 Nov).
class ManualAttendanceRequest {
  const ManualAttendanceRequest({
    required this.day,
    required this.checkIn,
    required this.checkOut,
    required this.reason,
    this.notes = '',
    this.branch,
  });

  final DateTime day;
  final TimeOfDay checkIn;
  final TimeOfDay checkOut;
  final String reason;
  final String notes;
  final Branch? branch;

  static String _two(int v) => v.toString().padLeft(2, '0');

  Map<String, dynamic> toCallableData(Delegate delegate) => {
    'delegateId': delegate.uid,
    'organizationId': delegate.organizationUID.trim(),
    'companyId': delegate.companyUID.trim(),
    'branchId': branch?.id ?? '',
    'branchName': branch?.branchName ?? '',
    'day': '${day.year}-${_two(day.month)}-${_two(day.day)}',
    'checkInMinutes': checkIn.hour * 60 + checkIn.minute,
    'checkOutMinutes': checkOut.hour * 60 + checkOut.minute,
    'reason': reason.trim(),
    'notes': notes.trim(),
  };
}

/// The form's error, or null when it can be sent. Same rules as the server:
/// [day] and the times are a Cairo calendar day and Cairo wall times, so
/// "future" compares them with [now] read in Africa/Cairo, whatever the
/// browser's time zone (Codex review, 29 Nov). The server also checks the
/// delegate's other records and has the last word.
String? validateManualAttendance({
  required DateTime? day,
  required TimeOfDay? checkIn,
  required TimeOfDay? checkOut,
  required String? reason,
  required DateTime now,
}) {
  if (day == null) return HrManualAttendanceTexts.needDate;
  if (checkIn == null || checkOut == null) {
    return HrManualAttendanceTexts.needTimes;
  }
  final inMin = checkIn.hour * 60 + checkIn.minute;
  final outMin = checkOut.hour * 60 + checkOut.minute;
  if (outMin <= inMin) return HrManualAttendanceTexts.outBeforeIn;
  final today = cairoToday(now);
  final picked = DateTime(day.year, day.month, day.day);
  final c = CairoClock.toCairo(now);
  if (picked.isAfter(today) ||
      (picked == today && outMin > c.hour * 60 + c.minute)) {
    return HrManualAttendanceTexts.future;
  }
  if (reason == null || reason.trim().isEmpty) {
    return HrManualAttendanceTexts.needReason;
  }
  return null;
}

/// The Cairo calendar day of [now], as a date (no time).
DateTime cairoToday(DateTime now) {
  final c = CairoClock.toCairo(now);
  return DateTime(c.year, c.month, c.day);
}

/// Sends the request. Errors carry the server's Arabic message.
abstract class HrManualAttendanceApi {
  Future<void> add(Delegate delegate, ManualAttendanceRequest request);
}

class HrManualAttendanceException implements Exception {
  const HrManualAttendanceException(this.message);
  final String message;
  @override
  String toString() => message;
}

class FirebaseHrManualAttendanceApi implements HrManualAttendanceApi {
  FirebaseHrManualAttendanceApi([FirebaseFunctions? functions])
    : _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseFunctions _functions;

  @override
  Future<void> add(Delegate delegate, ManualAttendanceRequest request) async {
    try {
      await _functions
          .httpsCallable('hrAddManualAttendance')
          .call<dynamic>(request.toCallableData(delegate))
          .timeout(const Duration(seconds: 25));
    } on FirebaseFunctionsException catch (e) {
      final d = e.details;
      final m = d is Map ? d['message'] : null;
      throw HrManualAttendanceException(
        m is String && m.trim().isNotEmpty ? m : HrManualAttendanceTexts.failed,
      );
    } on TimeoutException {
      throw const HrManualAttendanceException(HrManualAttendanceTexts.failed);
    }
  }
}

/// Opens the form. Returns true when the session was added.
Future<bool> showHrManualAttendanceDialog(
  BuildContext context, {
  required Delegate delegate,
  required List<Branch> branches,
  HrManualAttendanceApi? api,
  DateTime Function()? now,
}) async {
  final r = await showTashilDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => HrManualAttendanceDialog(
      delegate: delegate,
      branches: branches,
      api: api ?? FirebaseHrManualAttendanceApi(),
      now: now ?? DateTime.now,
    ),
  );
  return r == true;
}

class HrManualAttendanceDialog extends StatefulWidget {
  const HrManualAttendanceDialog({
    super.key,
    required this.delegate,
    required this.branches,
    required this.api,
    required this.now,
  });

  final Delegate delegate;
  final List<Branch> branches;
  final HrManualAttendanceApi api;
  final DateTime Function() now;

  @override
  State<HrManualAttendanceDialog> createState() =>
      _HrManualAttendanceDialogState();
}

class _HrManualAttendanceDialogState extends State<HrManualAttendanceDialog> {
  DateTime? _day;
  TimeOfDay? _in;
  TimeOfDay? _out;
  String? _reason = kManualAttendanceReasons.first;
  Branch? _branch;
  final _notes = TextEditingController();
  String? _error;
  bool _saving = false;
  bool _dirty = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _set(VoidCallback f) => setState(() {
    f();
    _dirty = true;
    _error = null;
  });

  Future<void> _pickTime(bool checkIn) async {
    final t = await showTimePicker(
      context: context,
      initialTime:
          (checkIn ? _in : _out) ??
          TimeOfDay(hour: checkIn ? 9 : 17, minute: 0),
    );
    if (t != null) _set(() => checkIn ? _in = t : _out = t);
  }

  Future<void> _save() async {
    final err = validateManualAttendance(
      day: _day,
      checkIn: _in,
      checkOut: _out,
      reason: _reason,
      now: widget.now(),
    );
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.api.add(
        widget.delegate,
        ManualAttendanceRequest(
          day: _day!,
          checkIn: _in!,
          checkOut: _out!,
          reason: _reason!,
          notes: _notes.text,
          branch: _branch,
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e is HrManualAttendanceException
            ? e.message
            : HrManualAttendanceTexts.failed;
      });
    }
  }

  Widget _timeButton(String label, TimeOfDay? value, bool checkIn) {
    return OutlinedButton.icon(
      key: Key(checkIn ? 'manual_att_in' : 'manual_att_out'),
      onPressed: _saving ? null : () => _pickTime(checkIn),
      icon: const Icon(Icons.schedule_rounded),
      label: Text(
        value == null
            ? '$label: ${HrManualAttendanceTexts.pickTime}'
            : '$label: ${value.format(context)}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final today = cairoToday(widget.now());
    return FormDialog(
      title: HrManualAttendanceTexts.title,
      saveLabel: HrManualAttendanceTexts.save,
      dirty: _dirty,
      saving: _saving,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.delegate.fullName, style: text.titleSmall),
          const SizedBox(height: TashilSpacing.sm),
          Text(
            HrManualAttendanceTexts.hint,
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: TashilSpacing.lg),
          DateField(
            key: const Key('manual_att_day'),
            label: HrManualAttendanceTexts.date,
            value: _day,
            firstDate: DateTime(today.year, today.month - 3, 1),
            lastDate: DateTime(today.year, today.month, today.day),
            onChanged: (d) => _set(() => _day = d),
          ),
          const SizedBox(height: TashilSpacing.md),
          _timeButton(HrManualAttendanceTexts.checkIn, _in, true),
          const SizedBox(height: TashilSpacing.sm),
          _timeButton(HrManualAttendanceTexts.checkOut, _out, false),
          const SizedBox(height: TashilSpacing.md),
          if (widget.branches.isNotEmpty) ...[
            DropdownMenu<Branch?>(
              key: const Key('manual_att_branch'),
              expandedInsets: EdgeInsets.zero,
              label: const Text(HrManualAttendanceTexts.branch),
              initialSelection: _branch,
              onSelected: (b) => _set(() => _branch = b),
              dropdownMenuEntries: [
                const DropdownMenuEntry<Branch?>(
                  value: null,
                  label: HrManualAttendanceTexts.noBranch,
                ),
                for (final b in widget.branches)
                  DropdownMenuEntry<Branch?>(value: b, label: b.branchName),
              ],
            ),
            const SizedBox(height: TashilSpacing.md),
          ],
          DropdownMenu<String>(
            key: const Key('manual_att_reason'),
            expandedInsets: EdgeInsets.zero,
            label: const Text(HrManualAttendanceTexts.reason),
            initialSelection: _reason,
            onSelected: (r) => _set(() => _reason = r),
            dropdownMenuEntries: [
              for (final r in kManualAttendanceReasons)
                DropdownMenuEntry<String>(value: r, label: r),
            ],
          ),
          const SizedBox(height: TashilSpacing.md),
          TextField(
            key: const Key('manual_att_notes'),
            controller: _notes,
            maxLength: 500,
            maxLines: 2,
            onChanged: (_) => _dirty = true,
            decoration: const InputDecoration(
              labelText: HrManualAttendanceTexts.notes,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: TashilSpacing.sm),
            Text(
              _error!,
              key: const Key('manual_att_error'),
              style: text.bodyMedium?.copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

/// «يدوي»: a session HR added by hand (TAS-395); the reason in the tooltip.
class AttendanceManualLabel extends StatelessWidget {
  const AttendanceManualLabel({super.key, this.reason});

  final String? reason;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final r = reason?.trim() ?? '';
    return Tooltip(
      message: r.isEmpty
          ? 'حضور أضافه قسم الموارد البشرية يدويًا'
          : 'حضور أضافه قسم الموارد البشرية: $r',
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: TashilSpacing.sm,
          vertical: TashilSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(TashilRadius.small),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.edit_calendar_rounded,
              size: 14,
              color: scheme.onSecondaryContainer,
            ),
            const SizedBox(width: TashilSpacing.xs),
            Flexible(
              child: Text(
                HrManualAttendanceTexts.label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSecondaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
