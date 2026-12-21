import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:material_ui/material_ui.dart';

import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/date_time_fields.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:delegate_app/features/hr/data/company_time_zone_cache.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-395: HR adds a full session for a delegate who could not record one
/// (e.g. a new phone waiting for approval), so payroll does not count the
/// day absent. The server callable `hrAddManualAttendance` checks the role,
/// the company, the time and the day, and writes the session + audit.

/// The Arabic texts. They stay the values [validateManualAttendance] returns
/// (tests compare them); the screen shows them through
/// [hrManualAttendanceText] in the app language (TAS-731).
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
      'الأوقات بالتوقيت المحلي للشركة. تُحسب الجلسة حضورًا عاديًا في الرواتب، وتظهر بعلامة «يدوي» مع السبب. '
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

/// Ready reasons; the first one is the case the feature is for. The Arabic
/// text is the value saved on the session; the menu shows it through
/// [hrManualAttendanceText].
const List<String> kManualAttendanceReasons = [
  'جهاز جديد بانتظار الموافقة',
  'مشكلة في التطبيق أو الهاتف',
  'عمل خارج الفرع بتكليف',
  'سبب آخر',
];

/// TAS-731: [arabic] (one of [HrManualAttendanceTexts] or
/// [kManualAttendanceReasons]) in the language of [l10n]. Any other text
/// (a server message, a reason typed elsewhere) and a null [l10n] stay as
/// they are.
String hrManualAttendanceText(AppLocalizations? l10n, String arabic) {
  if (l10n == null) return arabic;
  return switch (arabic) {
    HrManualAttendanceTexts.title => l10n.hrAttManualTitle,
    HrManualAttendanceTexts.save => l10n.hrAttManualSave,
    HrManualAttendanceTexts.date => l10n.hrAttManualDay,
    HrManualAttendanceTexts.checkIn => l10n.hrAttManualCheckIn,
    HrManualAttendanceTexts.checkOut => l10n.hrAttManualCheckOut,
    HrManualAttendanceTexts.branch => l10n.branchField,
    HrManualAttendanceTexts.noBranch => l10n.hrAttManualNoBranch,
    HrManualAttendanceTexts.reason => l10n.reasonField,
    HrManualAttendanceTexts.notes => l10n.hrAttManualNotes,
    HrManualAttendanceTexts.pickTime => l10n.hrAttManualPickTime,
    HrManualAttendanceTexts.hint => l10n.hrAttManualHint,
    HrManualAttendanceTexts.needDate => l10n.hrAttManualNeedDate,
    HrManualAttendanceTexts.needTimes => l10n.hrAttManualNeedTimes,
    HrManualAttendanceTexts.outBeforeIn => l10n.hrAttManualOutBeforeIn,
    HrManualAttendanceTexts.future => l10n.hrAttManualFuture,
    HrManualAttendanceTexts.needReason => l10n.hrAttManualNeedReason,
    HrManualAttendanceTexts.added => l10n.hrAttManualAdded,
    HrManualAttendanceTexts.failed => l10n.hrAttManualFailed,
    HrManualAttendanceTexts.label => l10n.hrAttManualLabel,
    'جهاز جديد بانتظار الموافقة' => l10n.hrAttManualReasonNewDevice,
    'مشكلة في التطبيق أو الهاتف' => l10n.hrAttManualReasonAppProblem,
    'عمل خارج الفرع بتكليف' => l10n.hrAttManualReasonOffsite,
    'سبب آخر' => l10n.hrAttManualReasonOther,
    _ => arabic,
  };
}

/// Who sees the button: HR, the company supervisor (= company admin) and the
/// super admin. The server checks again (and the company).
bool mayAddManualAttendance(Delegate? viewer) => switch (viewer?.role) {
  UserRole.hr || UserRole.admin || UserRole.superAdmin => true,
  _ => false,
};

/// The request the dialog builds. Times are a calendar day and clock times
/// in the company's zone (TAS-786: Asia/Dubai for an AED company, else
/// Africa/Cairo): the server builds the instants in that zone, so an HR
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
/// [day] and the times are a calendar day and wall times in the company's
/// [zone], so "future" compares them with [now] read in that zone, whatever
/// the browser's time zone (Codex review, 29 Nov; TAS-786). The server also checks the
/// delegate's other records and has the last word.
String? validateManualAttendance({
  required DateTime? day,
  required TimeOfDay? checkIn,
  required TimeOfDay? checkOut,
  required String? reason,
  required DateTime now,
  String zone = CompanyClock.cairoZone,
}) {
  if (day == null) return HrManualAttendanceTexts.needDate;
  if (checkIn == null || checkOut == null) {
    return HrManualAttendanceTexts.needTimes;
  }
  final inMin = checkIn.hour * 60 + checkIn.minute;
  final outMin = checkOut.hour * 60 + checkOut.minute;
  if (outMin <= inMin) return HrManualAttendanceTexts.outBeforeIn;
  final today = CompanyClock.today(now, zone);
  final picked = DateTime(day.year, day.month, day.day);
  final c = CompanyClock.toZone(now, zone);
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
DateTime cairoToday(DateTime now) =>
    CompanyClock.today(now, CompanyClock.cairoZone);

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
    this.zoneOf,
  });

  final Delegate delegate;
  final List<Branch> branches;
  final HrManualAttendanceApi api;
  final DateTime Function() now;

  /// TAS-786: the zone of a company; [CompanyTimeZoneCache.resolve] when null.
  final Future<String> Function(String companyId)? zoneOf;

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
  String _zone = CompanyClock.cairoZone;

  @override
  void initState() {
    super.initState();
    final companyId = widget.delegate.companyUID.trim();
    if (companyId.isEmpty) return;
    final zoneOf = widget.zoneOf ?? CompanyTimeZoneCache().resolve;
    zoneOf(companyId).then((zone) {
      if (mounted && zone != _zone) setState(() => _zone = zone);
    }, onError: (_) {});
  }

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
      zone: _zone,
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
    final l10n = AppLocalizations.of(context);
    return OutlinedButton.icon(
      key: Key(checkIn ? 'manual_att_in' : 'manual_att_out'),
      onPressed: _saving ? null : () => _pickTime(checkIn),
      icon: const Icon(Icons.schedule_rounded),
      label: Text(
        value == null
            ? '$label: ${hrManualAttendanceText(l10n, HrManualAttendanceTexts.pickTime)}'
            : '$label: ${value.format(context)}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final today = CompanyClock.today(widget.now(), _zone);
    // Nullable: without the app delegates (tests) the texts stay Arabic.
    final l10n = AppLocalizations.of(context);
    String t(String arabic) => hrManualAttendanceText(l10n, arabic);
    return FormDialog(
      title: t(HrManualAttendanceTexts.title),
      saveLabel: t(HrManualAttendanceTexts.save),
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
            t(HrManualAttendanceTexts.hint),
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: TashilSpacing.lg),
          DateField(
            key: const Key('manual_att_day'),
            label: t(HrManualAttendanceTexts.date),
            value: _day,
            firstDate: DateTime(today.year, today.month - 3, 1),
            lastDate: DateTime(today.year, today.month, today.day),
            onChanged: (d) => _set(() => _day = d),
          ),
          const SizedBox(height: TashilSpacing.md),
          _timeButton(t(HrManualAttendanceTexts.checkIn), _in, true),
          const SizedBox(height: TashilSpacing.sm),
          _timeButton(t(HrManualAttendanceTexts.checkOut), _out, false),
          const SizedBox(height: TashilSpacing.md),
          if (widget.branches.isNotEmpty) ...[
            DropdownMenu<Branch?>(
              key: const Key('manual_att_branch'),
              expandedInsets: EdgeInsets.zero,
              label: Text(t(HrManualAttendanceTexts.branch)),
              initialSelection: _branch,
              onSelected: (b) => _set(() => _branch = b),
              dropdownMenuEntries: [
                DropdownMenuEntry<Branch?>(
                  value: null,
                  label: t(HrManualAttendanceTexts.noBranch),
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
            label: Text(t(HrManualAttendanceTexts.reason)),
            initialSelection: _reason,
            onSelected: (r) => _set(() => _reason = r),
            dropdownMenuEntries: [
              for (final r in kManualAttendanceReasons)
                DropdownMenuEntry<String>(value: r, label: t(r)),
            ],
          ),
          const SizedBox(height: TashilSpacing.md),
          TextField(
            key: const Key('manual_att_notes'),
            controller: _notes,
            maxLength: 500,
            maxLines: 2,
            onChanged: (_) => _dirty = true,
            decoration: InputDecoration(
              labelText: t(HrManualAttendanceTexts.notes),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: TashilSpacing.sm),
            Text(
              t(_error!),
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
    // Nullable: without the app delegates (tests) the texts stay Arabic.
    final l10n = AppLocalizations.of(context);
    final shown = hrManualAttendanceText(l10n, r);
    return Tooltip(
      message: r.isEmpty
          ? (l10n?.hrAttManualAddedByHr ??
                'حضور أضافه قسم الموارد البشرية يدويًا')
          : (l10n?.hrAttManualAddedByHrReason(shown) ??
                'حضور أضافه قسم الموارد البشرية: $r'),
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
                hrManualAttendanceText(l10n, HrManualAttendanceTexts.label),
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
