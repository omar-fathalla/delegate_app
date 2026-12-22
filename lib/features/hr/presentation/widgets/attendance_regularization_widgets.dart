import 'dart:async';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' hide Bidi, TextDirection;
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/date_time_fields.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:delegate_app/features/hr/data/attendance_regularization.dart';
import 'package:delegate_app/features/hr/data/company_time_zone_cache.dart';
import 'package:delegate_app/features/hr/data/leave_attachment_path.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-1104: the delegate's attendance correction request (form, status
/// cards) and HR's list with approve / reject. The server callables check
/// everything again; the client checks only to give a quick answer.

/// How many days back the form offers (the server's MAX_BACK_DAYS).
const int kRegularizationBackDays = 7;

String _two(int v) => v.toString().padLeft(2, '0');

/// `YYYY-MM-DD` of a calendar day.
String regularizationDayKey(DateTime d) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// Clock time of [t] in [zone], e.g. «09:02 ص», with the digits isolated.
String regularizationTime(BuildContext context, DateTime t, String zone) {
  final z = CompanyClock.toZone(t, zone);
  return regularizationIsolateDigits(
    TimeOfDay(hour: z.hour, minute: z.minute).format(context),
  );
}

/// TAS-1110: only the clock digits go in the LTR isolate, so «9:00 ص»
/// keeps ص after the time in Arabic (the whole string isolated showed
/// «ص 9:00»).
String regularizationIsolateDigits(String time) =>
    time.replaceAllMapped(RegExp(r'\d{1,2}:\d{2}'), (m) => Bidi.ltr(m[0]!));

/// «in - out» of a session, or a dash for a missing end.
String regularizationSpan(
  BuildContext context,
  DateTime? inT,
  DateTime? outT,
  String zone,
) {
  final l10n = AppLocalizations.of(context)!;
  if (inT == null) return l10n.regNothing;
  final a = regularizationTime(context, inT, zone);
  final b = outT == null
      ? l10n.regNoCheckOut
      : regularizationTime(context, outT, zone);
  return '$a - $b';
}

/// The form's checks, in order; null when the request may be sent.
/// [now] and the times are compared in the company's [zone].
String? validateRegularization(
  AppLocalizations l10n, {
  required DateTime day,
  required TimeOfDay? checkIn,
  required TimeOfDay? checkOut,
  required String reason,
  required DateTime now,
  required String zone,
  DateTime? originalIn,
  DateTime? originalOut,
}) {
  if (checkIn == null || checkOut == null) return l10n.regNeedTimes;
  final inMin = checkIn.hour * 60 + checkIn.minute;
  final outMin = checkOut.hour * 60 + checkOut.minute;
  if (outMin <= inMin) return l10n.regOutBeforeIn;
  final loc = CompanyClock.location(zone);
  final outAt = tz.TZDateTime(
    loc,
    day.year,
    day.month,
    day.day,
    checkOut.hour,
    checkOut.minute,
  );
  if (outAt.isAfter(now)) return l10n.regFuture;
  if (reason.trim().isEmpty) return l10n.regNeedReason;
  if (originalIn != null && originalOut != null) {
    final oi = CompanyClock.toZone(originalIn, zone);
    final oo = CompanyClock.toZone(originalOut, zone);
    if (oi.hour * 60 + oi.minute == inMin &&
        oo.hour * 60 + oo.minute == outMin) {
      return l10n.regNoChange;
    }
  }
  return null;
}

/// Opens the form. Returns true when a request was sent.
Future<bool> showRegularizationForm(
  BuildContext context, {
  required Delegate delegate,
  AttendanceRegularizationApi? api,
  DateTime Function()? now,
  Future<String> Function(String companyId)? zoneOf,
}) async {
  final r = await showTashilDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => RegularizationFormDialog(
      delegate: delegate,
      api: api ?? FirebaseAttendanceRegularizationApi(),
      now: now ?? DateTime.now,
      zoneOf: zoneOf,
    ),
  );
  return r == true;
}

class RegularizationFormDialog extends StatefulWidget {
  const RegularizationFormDialog({
    super.key,
    required this.delegate,
    required this.api,
    required this.now,
    this.zoneOf,
    this.upload,
    this.pickTime,
  });

  final Delegate delegate;
  final AttendanceRegularizationApi api;
  final DateTime Function() now;
  final Future<String> Function(String companyId)? zoneOf;

  /// Uploads the picked photo and returns its Storage path (tests swap it).
  final Future<String> Function(XFile file, String path)? upload;

  /// Picks a time ([showTimePicker] when null; tests swap it).
  final Future<TimeOfDay?> Function(BuildContext context, TimeOfDay initial)?
  pickTime;

  @override
  State<RegularizationFormDialog> createState() =>
      _RegularizationFormDialogState();
}

class _RegularizationFormDialogState extends State<RegularizationFormDialog> {
  String _zone = CompanyClock.cairoZone;
  late DateTime _day;
  List<RegularizationSession> _all = const [];
  RegularizationSession? _session;
  TimeOfDay? _in;
  TimeOfDay? _out;
  final _reason = TextEditingController();
  XFile? _photo;
  bool _saving = false;
  bool _dirty = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final today = CompanyClock.today(widget.now(), _zone);
    _day = today.subtract(const Duration(days: 1));
    final companyId = widget.delegate.companyUID.trim();
    final zoneOf = widget.zoneOf ?? CompanyTimeZoneCache().resolve;
    if (companyId.isNotEmpty) {
      zoneOf(companyId).then((zone) {
        if (mounted && zone != _zone) {
          setState(() => _zone = zone);
          _pickDay(_day, markDirty: false);
        }
      }, onError: (_) {});
    }
    widget.api
        .recentSessions(companyId, widget.delegate.uid)
        .then((s) {
          if (!mounted) return;
          _all = s;
          _pickDay(_day, markDirty: false);
        })
        .catchError((_) {});
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  // _day is a plain date; the session's day is read in the company's zone.
  List<RegularizationSession> get _daySessions => _all.where((s) {
    final z = CompanyClock.toZone(s.checkIn, _zone);
    return z.year == _day.year && z.month == _day.month && z.day == _day.day;
  }).toList();

  TimeOfDay _tod(DateTime t) {
    final z = CompanyClock.toZone(t, _zone);
    return TimeOfDay(hour: z.hour, minute: z.minute);
  }

  void _useSession(RegularizationSession? s) {
    _session = s;
    if (s != null) {
      _in = _tod(s.checkIn);
      _out = s.checkOut == null ? null : _tod(s.checkOut!);
    }
  }

  void _pickDay(DateTime d, {bool markDirty = true}) => setState(() {
    _day = DateTime(d.year, d.month, d.day);
    final list = _daySessions;
    // A missing check-out first: that is what the feature is mostly for.
    final open = list.where((s) => s.checkOut == null);
    _useSession(
      open.isNotEmpty ? open.first : (list.isEmpty ? null : list.first),
    );
    if (list.isEmpty) {
      _in = null;
      _out = null;
    }
    if (markDirty) _dirty = true;
    _error = null;
  });

  void _set(VoidCallback f) => setState(() {
    f();
    _dirty = true;
    _error = null;
  });

  Future<void> _pickTime(bool checkIn) async {
    final initial =
        (checkIn ? _in : _out) ?? TimeOfDay(hour: checkIn ? 9 : 17, minute: 0);
    final t = widget.pickTime != null
        ? await widget.pickTime!(context, initial)
        : await showTimePicker(context: context, initialTime: initial);
    if (t != null) _set(() => checkIn ? _in = t : _out = t);
  }

  Future<void> _pickPhoto() async {
    final img = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );
    if (img != null) _set(() => _photo = img);
  }

  static Future<String> _defaultUpload(XFile file, String path) async {
    final ref = FirebaseStorage.instance.ref().child(path);
    final task = await ref.putData(
      await file.readAsBytes(),
      SettableMetadata(contentType: leaveAttachmentContentType(path)),
    );
    return task.ref.fullPath;
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    final err = validateRegularization(
      l10n,
      day: _day,
      checkIn: _in,
      checkOut: _out,
      reason: _reason.text,
      now: widget.now(),
      zone: _zone,
      originalIn: _session?.checkIn,
      originalOut: _session?.checkOut,
    );
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() => _saving = true);
    try {
      String? attachmentPath;
      if (_photo != null) {
        final name = _photo!.name.toLowerCase();
        final ext = name.contains('.') ? name.split('.').last : 'jpg';
        final path = leaveAttachmentStoragePath(
          organizationUID: widget.delegate.organizationUID,
          companyUID: widget.delegate.companyUID,
          uid: widget.delegate.uid,
          fileName:
              'regularization_${DateTime.now().millisecondsSinceEpoch}.$ext',
        );
        attachmentPath = await (widget.upload ?? _defaultUpload)(_photo!, path);
      }
      await widget.api.submit({
        'organizationId': widget.delegate.organizationUID,
        'companyId': widget.delegate.companyUID,
        'day': regularizationDayKey(_day),
        if (_session != null) 'attendanceSessionId': _session!.id,
        'checkInMinutes': _in!.hour * 60 + _in!.minute,
        'checkOutMinutes': _out!.hour * 60 + _out!.minute,
        'reason': _reason.text.trim(),
        'attachmentPath': ?attachmentPath,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e is RegularizationException && e.message != null
            ? e.message
            : l10n.regFailed;
      });
    }
  }

  Widget _timeField(String label, TimeOfDay? v, bool checkIn) {
    final l10n = AppLocalizations.of(context)!;
    return OutlinedButton.icon(
      key: Key(checkIn ? 'reg_in' : 'reg_out'),
      onPressed: _saving ? null : () => _pickTime(checkIn),
      icon: Icon(checkIn ? Icons.login_rounded : Icons.logout_rounded),
      label: Text(
        v == null
            ? '$label: ${l10n.regPickTime}'
            : '$label: ${regularizationIsolateDigits(v.format(context))}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final today = CompanyClock.today(widget.now(), _zone);
    final sessions = _daySessions;
    return FormDialog(
      title: l10n.regTitle,
      saveLabel: l10n.regSend,
      dirty: _dirty,
      saving: _saving,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DateField(
            key: const Key('reg_day'),
            label: l10n.regDay,
            value: _day,
            firstDate: today.subtract(
              const Duration(days: kRegularizationBackDays),
            ),
            lastDate: today,
            onChanged: (d) {
              if (d != null) _pickDay(d);
            },
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: TashilSpacing.lg,
              top: TashilSpacing.xs,
            ),
            child: Text(
              l10n.regDayHelper,
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: TashilSpacing.md),
          DropdownMenu<String>(
            // Rebuilt when the sessions load or the choice changes: the menu
            // reads initialSelection only once.
            key: ValueKey(
              'reg_session_${regularizationDayKey(_day)}_'
              '${sessions.length}_${_session?.id ?? ''}',
            ),
            expandedInsets: EdgeInsets.zero,
            label: Text(l10n.regSession),
            leadingIcon: const Icon(Icons.schedule_rounded),
            initialSelection: _session?.id ?? '',
            enabled: !_saving,
            onSelected: (id) => _set(() {
              final s = sessions.where((s) => s.id == id);
              _useSession(s.isEmpty ? null : s.first);
            }),
            dropdownMenuEntries: [
              for (final s in sessions)
                DropdownMenuEntry<String>(
                  value: s.id,
                  label: regularizationSpan(
                    context,
                    s.checkIn,
                    s.checkOut,
                    _zone,
                  ),
                ),
              DropdownMenuEntry<String>(value: '', label: l10n.regNoSession),
            ],
          ),
          if (_session != null) ...[
            const SizedBox(height: TashilSpacing.sm),
            Text(
              l10n.regRecordedNow(
                regularizationSpan(
                  context,
                  _session!.checkIn,
                  _session!.checkOut,
                  _zone,
                ),
              ),
              key: const Key('reg_recorded'),
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: TashilSpacing.md),
          _timeField(l10n.regCheckIn, _in, true),
          const SizedBox(height: TashilSpacing.sm),
          _timeField(l10n.regCheckOut, _out, false),
          const SizedBox(height: TashilSpacing.md),
          TextField(
            key: const Key('reg_reason'),
            controller: _reason,
            maxLength: 200,
            maxLines: 3,
            enabled: !_saving,
            onChanged: (_) => _dirty = true,
            decoration: InputDecoration(
              labelText: '${l10n.regReason} *',
              alignLabelWithHint: true,
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const Key('reg_photo'),
              onPressed: _saving ? null : _pickPhoto,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(
                _photo == null ? l10n.regAttach : l10n.regAttachChange,
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: TashilSpacing.sm),
            Text(
              _error!,
              key: const Key('reg_error'),
              style: text.bodyMedium?.copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

/// Compact status label of a request (never a tinted card).
class RegularizationStatusLabel extends StatelessWidget {
  const RegularizationStatusLabel(this.status, {super.key});
  final RegularizationStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final sem = TashilSemanticColors.of(context);
    return switch (status) {
      RegularizationStatus.pending => SummaryLabel(
        l10n.regStatusPending,
        container: sem.warningContainer,
        onContainer: sem.onWarningContainer,
      ),
      RegularizationStatus.approved => SummaryLabel(
        l10n.regStatusApproved,
        container: sem.successContainer,
        onContainer: sem.onSuccessContainer,
      ),
      RegularizationStatus.rejected => SummaryLabel(
        l10n.regStatusRejected,
        container: cs.errorContainer,
        onContainer: cs.onErrorContainer,
      ),
      RegularizationStatus.cancelled => SummaryLabel(
        l10n.regStatusCancelled,
        container: cs.surfaceContainerHighest,
        onContainer: cs.onSurfaceVariant,
      ),
    };
  }
}

String _dayLabel(BuildContext context, String day) {
  final d = DateTime.tryParse(day);
  if (d == null) return day;
  final lang = Localizations.localeOf(context).languageCode;
  return '${DateFormat.EEEE(lang).format(d)} ${Bidi.ltr(DateFormat('dd/MM/yyyy').format(d))}';
}

/// The delegate's card of one request: recorded vs requested, the status,
/// who answered and why it was rejected; cancel while pending.
class RegularizationRequestCard extends StatelessWidget {
  const RegularizationRequestCard({
    super.key,
    required this.request,
    this.onCancel,
  });

  final AttendanceRegularizationRequest request;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final r = request;
    final zone = r.zone.isEmpty ? CompanyClock.cairoZone : r.zone;
    final notes = <String>[
      if (r.reviewedByName.isNotEmpty &&
          r.status != RegularizationStatus.cancelled)
        l10n.regReviewedBy(r.reviewedByName),
      if (r.status == RegularizationStatus.rejected && r.reviewNote.isNotEmpty)
        l10n.regRejectNote(r.reviewNote),
    ];
    final cs = Theme.of(context).colorScheme;
    return Column(
      key: Key('reg_card_${r.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SummaryCard(
          icon: Icons.edit_calendar_rounded,
          title: l10n.regTitle,
          subtitle: _dayLabel(context, r.day),
          labels: [RegularizationStatusLabel(r.status)],
          action: r.isPending && onCancel != null
              ? IconButton(
                  key: Key('reg_cancel_${r.id}'),
                  tooltip: l10n.regCancel,
                  onPressed: onCancel,
                  icon: const Icon(Icons.close_rounded),
                )
              : null,
          facts: [
            SummaryFact(
              label: l10n.regRecorded,
              value: regularizationSpan(
                context,
                r.originalCheckIn,
                r.originalCheckOut,
                zone,
              ),
            ),
            SummaryFact(
              label: l10n.regRequested,
              value: regularizationSpan(
                context,
                r.requestedCheckIn,
                r.requestedCheckOut,
                zone,
              ),
            ),
          ],
          margin: notes.isEmpty
              ? const EdgeInsetsDirectional.only(bottom: TashilSpacing.sm)
              : EdgeInsets.zero,
        ),
        if (notes.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              TashilSpacing.lg,
              TashilSpacing.xs,
              TashilSpacing.lg,
              TashilSpacing.md,
            ),
            child: Text(
              notes.join(' · '),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// The delegate's section in «طلباتي»: a button for a new request and the
/// cards of its requests (newest first, pending on top).
class DelegateRegularizationSection extends StatefulWidget {
  const DelegateRegularizationSection({
    super.key,
    required this.delegate,
    this.api,
    this.showHeader = true,
  });

  final Delegate delegate;
  final AttendanceRegularizationApi? api;

  /// The title and «new request» row; off inside the «تعديل الحضور» tab,
  /// where the screen's FAB opens the form.
  final bool showHeader;

  @override
  State<DelegateRegularizationSection> createState() =>
      _DelegateRegularizationSectionState();
}

class _DelegateRegularizationSectionState
    extends State<DelegateRegularizationSection> {
  late final AttendanceRegularizationApi _api =
      widget.api ?? FirebaseAttendanceRegularizationApi();
  // Not final: «إعادة المحاولة» listens again (a failed listener stops).
  late Stream<List<AttendanceRegularizationRequest>> _stream = _open();

  Stream<List<AttendanceRegularizationRequest>> _open() =>
      _api.watchOwn(widget.delegate.companyUID, widget.delegate.uid);

  Future<void> _new() async {
    final l10n = AppLocalizations.of(context)!;
    final sent = await showRegularizationForm(
      context,
      delegate: widget.delegate,
      api: _api,
    );
    if (sent && mounted) showTashilSnackBar(context, l10n.regSent);
  }

  Future<void> _cancel(AttendanceRegularizationRequest r) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showTashilDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.regCancelConfirm),
        content: Text(l10n.regCancelBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          TextButton(
            key: const Key('reg_cancel_confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.regCancel),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _api.cancel(r.id);
      if (mounted) showTashilSnackBar(context, l10n.regCancelled);
    } catch (e) {
      if (!mounted) return;
      showTashilSnackBar(
        context,
        e is RegularizationException && e.message != null
            ? e.message!
            : l10n.regFailed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    return StreamBuilder<List<AttendanceRegularizationRequest>>(
      stream: _stream,
      builder: (context, snap) {
        final items = snap.data ?? const <AttendanceRegularizationRequest>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showHeader)
              Row(
                children: [
                  Expanded(
                    child: Text(l10n.regSection, style: text.titleSmall),
                  ),
                  FilledButton.tonalIcon(
                    key: const Key('reg_new'),
                    onPressed: _new,
                    icon: const Icon(Icons.edit_calendar_rounded),
                    label: Text(l10n.regNewRequest),
                  ),
                ],
              ),
            if (widget.showHeader) const SizedBox(height: TashilSpacing.sm),
            if (snap.hasError)
              Padding(
                padding: const EdgeInsets.all(TashilSpacing.xl),
                child: Column(
                  children: [
                    Text(
                      l10n.regLoadFailed,
                      key: const Key('reg_load_failed'),
                      textAlign: TextAlign.center,
                      style: text.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: TashilSpacing.md),
                    FilledButton.tonal(
                      key: const Key('reg_retry'),
                      onPressed: () => setState(() => _stream = _open()),
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              ),
            if (!widget.showHeader && snap.hasData && items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(TashilSpacing.xl),
                child: Text(
                  l10n.regEmptyDelegate,
                  key: const Key('reg_empty'),
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            for (final r in items)
              RegularizationRequestCard(request: r, onCancel: () => _cancel(r)),
          ],
        );
      },
    );
  }
}

/// Stream of the delegate's pending correction requests (the «طلباتي» badge).
Stream<int> pendingRegularizationCount(
  Delegate d, {
  AttendanceRegularizationApi? api,
}) => (api ?? FirebaseAttendanceRegularizationApi())
    .watchOwn(d.companyUID, d.uid)
    .map((l) => l.where((r) => r.isPending).length);

/// Two tabs (mockup TAS-1104): attendance corrections first, the screen's
/// existing content second. It opens on the existing content and moves to
/// the corrections tab once, when the first count says some are pending
/// and the person has not picked a tab yet. The count also shows as a
/// badge on the corrections tab.
class RegularizationTabs extends StatefulWidget {
  const RegularizationTabs({
    super.key,
    required this.correctionsLabel,
    required this.otherLabel,
    required this.corrections,
    required this.other,
    required this.pendingCount,
    this.onIndexChanged,
  });

  final String correctionsLabel;
  final String otherLabel;
  final Widget corrections;
  final Widget other;
  final Stream<int> pendingCount;
  final ValueChanged<int>? onIndexChanged;

  @override
  State<RegularizationTabs> createState() => _RegularizationTabsState();
}

class _RegularizationTabsState extends State<RegularizationTabs>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: 1,
  );
  StreamSubscription<int>? _sub;
  int _pending = 0;
  bool _picked = false;
  bool _first = true;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (_tabs.indexIsChanging) _picked = true;
      if (!_tabs.indexIsChanging) widget.onIndexChanged?.call(_tabs.index);
    });
    _sub = widget.pendingCount.listen((n) {
      if (!mounted) return;
      setState(() => _pending = n);
      if (_first && !_picked && n > 0) _tabs.animateTo(0);
      _first = false;
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          key: const Key('reg_tabs'),
          controller: _tabs,
          tabs: [
            Tab(
              key: const Key('reg_tab_corrections'),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      widget.correctionsLabel,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_pending > 0) ...[
                    const SizedBox(width: TashilSpacing.sm),
                    Badge(label: Text(Bidi.ltr('$_pending'))),
                  ],
                ],
              ),
            ),
            Tab(key: const Key('reg_tab_other'), text: widget.otherLabel),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [widget.corrections, widget.other],
          ),
        ),
      ],
    );
  }
}
