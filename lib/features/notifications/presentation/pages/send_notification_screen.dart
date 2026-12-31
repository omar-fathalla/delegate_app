import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/constants/cloud_functions.dart';
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/desktop_table.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/design/widgets/menus.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/core/l10n/short_time.dart';
import 'package:delegate_app/core/org/org_scope.dart';
import 'package:delegate_app/core/utils/day_label.dart';
import 'package:delegate_app/core/widgets/keyed_stream_builder.dart';
import 'package:delegate_app/features/notifications/data/send_staff_notification_request.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';

/// Sent-log time for newest-first sorting; pending server timestamps first.
@visibleForTesting
DateTime sentAtOf(QueryDocumentSnapshot doc) {
  final data = doc.data() as Map<String, dynamic>?;
  final t = data?['createdAt'];
  return t is Timestamp ? t.toDate() : DateTime(9999);
}

/// Staff compose a push notification, see it as it lands on a phone, and
/// find what they sent (TAS-1181).
class SendNotificationScreen extends StatefulWidget {
  final Delegate senderDelegate;
  final bool showAppBar;

  @visibleForTesting
  final FirebaseFirestore? firestore;

  const SendNotificationScreen({
    super.key,
    required this.senderDelegate,
    this.showAppBar = true,
    this.firestore,
  });

  @override
  State<SendNotificationScreen> createState() => _SendNotificationScreenState();
}

class _SendNotificationScreenState extends State<SendNotificationScreen>
    with SingleTickerProviderStateMixin {
  FirebaseFirestore get _db => widget.firestore ?? FirebaseFirestore.instance;

  late final TabController _tabController;
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  final _phoneController = TextEditingController();

  String _targetAudience = 'all'; // 'all', 'org', 'role', 'user'
  String _selectedType = 'update'; // 'update', 'announcement', 'support_alert'
  String _selectedRole = 'delegate'; // + 'supervisor', 'marketing', 'admin'
  String? _selectedOrgUID;
  List<Map<String, dynamic>> _organizations = [];
  bool _isLoadingOrgs = true;
  bool _isSending = false;

  /// A new value subscribes to the sent log again (retry).
  int _logTry = 0;

  /// Form and preview side by side from this content width.
  static const _twoColumns = 920.0;

  @override
  void initState() {
    super.initState();
    // App update notices are for global staff only (TAS-268).
    if (!_isGlobalSender) _selectedType = 'announcement';
    _tabController = TabController(length: 2, vsync: this);
    _fetchOrganizations();
  }

  /// TAS-268: null for global staff (super admin / technical support);
  /// otherwise the only organization this sender may target.
  late final String? _orgScope = orgScopeFor(widget.senderDelegate);

  // Decision 2026-11-23 (TAS-216): only super admin / technical support
  // broadcast to the whole app; "all" from anyone else is their own scope
  // (the callable resolves it to their company or organization).
  bool get _isGlobalSender => _orgScope == null;
  bool get _isCompanySender =>
      widget.senderDelegate.companyUID.trim().isNotEmpty;

  @override
  void dispose() {
    _tabController.dispose();
    _titleController.dispose();
    _bodyController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _fetchOrganizations() async {
    try {
      final List<Map<String, dynamic>> orgs;
      final scope = _orgScope;
      if (scope != null) {
        // TAS-268: non-global staff only see their own organization.
        if (scope.isEmpty) {
          orgs = [];
        } else {
          final doc = await _db.collection('organizations').doc(scope).get();
          final data = doc.data() ?? const <String, dynamic>{};
          orgs = [
            {
              'uid': scope,
              'name':
                  data['name'] ??
                  data['organizationName'] ??
                  data['title'] ??
                  widget.senderDelegate.organizationName,
            },
          ];
        }
      } else {
        final snap = await _db.collection('organizations').get();
        orgs = snap.docs.map((doc) {
          final data = doc.data();
          return {
            'uid': doc.id,
            'name': data['name'] ?? data['title'] ?? doc.id,
          };
        }).toList();
      }

      if (mounted) {
        setState(() {
          _organizations = orgs;
          // An entry sent again while this loaded has chosen one already;
          // if it is gone the sender chooses, never another by default.
          if (_selectedOrgUID == null) {
            _selectedOrgUID = _organizations.firstOrNull?['uid'];
          } else if (!_knownOrg(_selectedOrgUID)) {
            _selectedOrgUID = null;
          }
          _isLoadingOrgs = false;
        });
      }
    } catch (e) {
      debugPrint('SendNotificationScreen: load organizations failed: $e');
      if (mounted) {
        setState(() {
          _isLoadingOrgs = false;
          final scope = _orgScope;
          if (scope != null && scope.isNotEmpty) {
            // Still let the sender target their own org by id.
            _organizations = [
              {
                'uid': scope,
                'name': widget.senderDelegate.organizationName.isNotEmpty
                    ? widget.senderDelegate.organizationName
                    : scope,
              },
            ];
            _selectedOrgUID = scope;
          }
        });
      }
    }
  }

  void _applyTemplate(_Template t) {
    setState(() {
      _titleController.text = t.title;
      _bodyController.text = t.body;
      _selectedType = t.type;
      _targetAudience = 'all';
    });
  }

  /// Fills the form from a sent entry, with the same people: the role or the
  /// organization of the entry, not the one left in the form.
  void _resend(Map<String, dynamic> data) {
    final type = data['type'] as String? ?? 'update';
    final kind = data['targetAudience'] as String? ?? 'all';
    final org = data['targetOrgId'] as String?;
    final role = data['targetRole'] as String?;
    setState(() {
      _titleController.text = data['title'] as String? ?? '';
      _bodyController.text = data['body'] as String? ?? '';
      _selectedType = !_isGlobalSender && type == 'update'
          ? 'announcement'
          : type;
      // The server logs "everyone" of a company sender as `company`. A
      // global sender cannot choose a company: its organization, never the
      // whole app.
      _targetAudience = switch (kind) {
        'company' => _isGlobalSender ? 'org' : 'all',
        'org' || 'role' || 'user' => kind,
        _ => 'all',
      };
      if (role != null && _roles.contains(role)) _selectedRole = role;
      if (_targetAudience == 'org') {
        _selectedOrgUID = _isLoadingOrgs || _knownOrg(org) ? org : null;
      }
      _phoneController.text = kind != 'user'
          ? ''
          : data['targetPhone'] as String? ??
                RegExp(
                  r'\+?\d{10,14}',
                ).firstMatch(data['targetName'] as String? ?? '')?.group(0) ??
                '';
    });
    _tabController.animateTo(0);
  }

  bool _knownOrg(String? uid) => _organizations.any((o) => o['uid'] == uid);

  static const _roles = ['delegate', 'supervisor', 'marketing', 'admin'];

  String _everyone(AppLocalizations l10n) => _isGlobalSender
      ? l10n.sndAllApp
      : _isCompanySender
      ? l10n.sndAllCompany
      : l10n.sndAllOrg;

  /// Who the form sends to now, for the confirmation.
  String _audienceName(AppLocalizations l10n) => switch (_targetAudience) {
    'role' => _roleName(l10n, _selectedRole),
    'org' =>
      _organizations
              .where((o) => o['uid'] == _selectedOrgUID)
              .map((o) => '${o['name']}')
              .firstOrNull ??
          '',
    'user' => Bidi.ltr(_phoneController.text.trim()),
    _ => _everyone(l10n),
  };

  Future<void> _sendNotification() async {
    if (_isSending || !_formKey.currentState!.validate()) return;
    final l10n = AppLocalizations.of(context)!;
    // A notification cannot be taken back.
    final confirmed = await showTashilDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.sndConfirmTitle),
        content: Text(l10n.sndConfirmBody(_audienceName(l10n))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            key: const Key('send_notification_confirm'),
            onPressed: () => Navigator.pop(c, true),
            child: Text(l10n.sendAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _isSending) return;
    setState(() => _isSending = true);

    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    final audience = _audienceName(l10n);

    try {
      // TAS-216: targeting and writes run in the scoped callable. The
      // server reads the sender's role and scope from users/{uid}.
      final payload = buildSendStaffNotificationPayload(
        title: title,
        body: body,
        type: _selectedType,
        audience: _targetAudience,
        role: _selectedRole,
        organizationUid: _selectedOrgUID,
        phone: _phoneController.text,
      );
      final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable(
            CloudCallableNames.sendStaffNotification,
            // Up to 10000 recipients: the server may take minutes.
            options: HttpsCallableOptions(timeout: const Duration(minutes: 5)),
          )
          .call<dynamic>(payload);
      final data = result.data is Map
          ? Map<String, dynamic>.from(result.data as Map)
          : const <String, dynamic>{};
      final sentCount = (data['sent'] as num?)?.toInt() ?? 0;

      if (sentCount == 0) {
        if (mounted) showTashilSnackBar(context, l10n.sndNobody);
        return;
      }

      // Optional local test chime on sender device
      try {
        final flutterLocalNotificationsPlugin =
            FlutterLocalNotificationsPlugin();
        const androidDetails = AndroidNotificationDetails(
          'task_notifications',
          'إشعارات المهام والتحديثات',
          importance: Importance.high,
          priority: Priority.high,
        );
        const notificationDetails = NotificationDetails(
          android: androidDetails,
        );
        await flutterLocalNotificationsPlugin.show(
          id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
          title: title,
          body: body,
          notificationDetails: notificationDetails,
        );
      } catch (_) {}

      if (mounted) {
        _titleController.clear();
        _bodyController.clear();
        _phoneController.clear();
        // One person: their name from the server, not the typed number.
        final person = _targetAudience == 'user'
            ? (data['targetName'] as String?)?.trim() ?? ''
            : '';
        showTashilSnackBar(
          context,
          l10n.sndSentTo(person.isEmpty ? audience : person),
        );
        _tabController.animateTo(1);
      }
    } on FirebaseFunctionsException catch (e) {
      final details = e.details;
      final reason = details is Map ? details['reason']?.toString() : null;
      if (mounted) {
        showTashilSnackBar(
          context,
          sendStaffNotificationErrorMessage(l10n, e.code, reason),
        );
      }
    } catch (e, st) {
      debugPrint('SendNotificationScreen: send failed: $e\n$st');
      if (mounted) {
        showTashilSnackBar(context, sendNotificationErrorMessage(l10n, e));
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tabBar = TabBar(
      controller: _tabController,
      tabs: [
        Tab(text: l10n.sndTabNew),
        Tab(text: l10n.sndTabSent),
      ],
    );
    final pages = TabBarView(
      controller: _tabController,
      children: [_compose(l10n), _sentLog(l10n)],
    );

    if (!widget.showAppBar) {
      return Column(
        children: [
          Material(color: scheme.surfaceContainer, child: tabBar),
          Expanded(child: pages),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.sndTitle), bottom: tabBar),
      body: pages,
    );
  }

  Widget _compose(AppLocalizations l10n) {
    return SnackBarClearance(
      builder: (context, clearance) => LayoutBuilder(
        builder: (context, constraints) {
          final wide =
              constraints.maxWidth >=
              MediaQuery.textScalerOf(context).scale(_twoColumns);
          final form = Form(key: _formKey, child: _fields(l10n));
          final preview = ListenableBuilder(
            listenable: Listenable.merge([_titleController, _bodyController]),
            builder: (context, _) => _PhonePreview(
              title: _titleController.text.trim(),
              body: _bodyController.text.trim(),
              isUpdate: _selectedType == 'update',
            ),
          );
          if (!wide) {
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                TashilSpacing.lg,
                TashilSpacing.lg,
                TashilSpacing.lg,
                TashilSpacing.lg + clearance,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  form,
                  const SizedBox(height: TashilSpacing.xl),
                  preview,
                ],
              ),
            );
          }
          return DesktopContent(
            builder: (context, margin, _) => SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                margin,
                TashilSpacing.xl,
                margin,
                TashilSpacing.xl + clearance,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: form),
                  const SizedBox(width: TashilSpacing.xxl),
                  Expanded(flex: 2, child: preview),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _fields(AppLocalizations l10n) {
    const gap = SizedBox(height: TashilSpacing.lg);
    const section = SizedBox(height: TashilSpacing.xl);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(l10n.sndTemplates),
        Wrap(
          spacing: TashilSpacing.sm,
          runSpacing: TashilSpacing.xs,
          children: [
            for (final t in _templates(l10n))
              // An icon, not an emoji in the label: the browser loads the
              // emoji font late and cut the end of the label (TAS-1176).
              ActionChip(
                avatar: Icon(t.icon),
                label: Text(t.label),
                onPressed: _isSending ? null : () => _applyTemplate(t),
              ),
          ],
        ),
        section,
        _SectionTitle(l10n.sndType),
        ButtonGroup<String>(
          variant: ButtonGroupVariant.connected,
          expand: true,
          selected: {_selectedType},
          onSelectionChanged: (v) => setState(() => _selectedType = v.first),
          items: [
            for (final type in [
              if (_isGlobalSender) 'update',
              'announcement',
              'support_alert',
            ])
              ButtonGroupItem(value: type, label: _typeName(l10n, type)),
          ],
        ),
        section,
        TashilTextFormField(
          key: const Key('send_notification_title'),
          label: l10n.sndFieldTitle,
          controller: _titleController,
          isRequired: true,
          enabled: !_isSending,
          textInputAction: TextInputAction.next,
          validator: (v) =>
              v == null || v.trim().isEmpty ? l10n.sndTitleRequired : null,
        ),
        gap,
        TashilTextFormField(
          key: const Key('send_notification_body'),
          label: l10n.sndFieldBody,
          controller: _bodyController,
          isRequired: true,
          enabled: !_isSending,
          lines: TextFieldLines.area,
          validator: (v) =>
              v == null || v.trim().isEmpty ? l10n.sndBodyRequired : null,
        ),
        section,
        _SectionTitle(l10n.sndAudience),
        RadioGroup<String>(
          groupValue: _targetAudience,
          onChanged: (v) => setState(() => _targetAudience = v!),
          child: Column(
            children: [
              for (final (value, label) in [
                ('all', _everyone(l10n)),
                ('role', l10n.sndByRole),
                ('org', l10n.sndByOrg),
                ('user', l10n.sndByUser),
              ])
                RadioListTile<String>(
                  key: ValueKey('send_notification_to_$value'),
                  value: value,
                  contentPadding: EdgeInsetsDirectional.zero,
                  title: Text(label),
                ),
            ],
          ),
        ),
        if (_targetAudience == 'role') ...[
          const SizedBox(height: TashilSpacing.sm),
          MenuSelectField<String>(
            key: const Key('send_notification_role'),
            value: _selectedRole,
            hintText: l10n.sndRole,
            options: [
              for (final r in _roles)
                MenuSelectOption(value: r, label: _roleName(l10n, r)),
            ],
            onChanged: (v) => setState(() => _selectedRole = v),
          ),
        ],
        if (_targetAudience == 'org') ...[
          const SizedBox(height: TashilSpacing.sm),
          if (_isLoadingOrgs)
            const Center(child: DelayedLoadingIndicator())
          else
            MenuSelectField<String>(
              key: const Key('send_notification_org'),
              value: _selectedOrgUID,
              hintText: l10n.selectOrganization,
              options: [
                for (final org in _organizations)
                  MenuSelectOption(
                    value: org['uid'] as String,
                    label: '${org['name']}',
                  ),
              ],
              onChanged: (v) => setState(() => _selectedOrgUID = v),
              validator: (v) => v == null ? l10n.selectOrganization : null,
            ),
        ],
        if (_targetAudience == 'user') ...[
          const SizedBox(height: TashilSpacing.sm),
          TashilTextFormField(
            key: const Key('send_notification_phone'),
            label: l10n.phoneNumberLabel,
            controller: _phoneController,
            isRequired: true,
            enabled: !_isSending,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            validator: (v) =>
                v == null || v.trim().isEmpty ? l10n.sndPhoneRequired : null,
          ),
        ],
        section,
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            key: const Key('send_notification_submit'),
            onPressed: _isSending ? null : _sendNotification,
            icon: _isSending
                ? const TashilLoadingIndicator(size: 24)
                : const Icon(Icons.send_rounded),
            label: Text(_isSending ? l10n.sndSendingNow : l10n.sndTitle),
          ),
        ),
      ],
    );
  }

  // The text goes to Arabic-speaking staff, so it stays Arabic in both
  // languages; only the label follows the app language.
  List<_Template> _templates(AppLocalizations l10n) => [
    // TAS-268: app update templates are for global staff only.
    if (_isGlobalSender) ...[
      _Template(
        icon: Icons.system_update_rounded,
        label: l10n.sndTplUpdate,
        title: 'تحديث إلزامي جديد متوفر للتطبيق 🚀',
        body:
            'يرجى تحديث التطبيق الآن فوراً من المتجر (Google Play أو App Store) لضمان استمرار الخدمة وتجنب أي انقطاع.',
        type: 'update',
      ),
      _Template(
        icon: Icons.auto_awesome_rounded,
        label: l10n.sndTplRelease,
        title: 'إصدار جديد متاح الآن ✨',
        body:
            'تم إطلاق إصدار جديد يضم ميزات وتحسينات جديدة للأداء. حدّث تطبيقك الآن لتجربة أسرع وأسهل.',
        type: 'update',
      ),
    ],
    _Template(
      icon: Icons.build_rounded,
      label: l10n.sndTplMaintenance,
      title: 'تنبيه: صيانة دورية مجدولة ⚙️',
      body:
          'نود إحاطتكم علماً بوجود أعمال صيانة دورية لتحسين كفاءة الخوادم، قد يحدث بطء طفيف لعدة دقائق.',
      type: 'announcement',
    ),
    _Template(
      icon: Icons.campaign_rounded,
      label: l10n.sndTplNotice,
      title: 'تعميم إداري هام 📋',
      body:
          'تنبيه لجميع منسوبي العمل، يرجى الالتزام بالتعليمات والمهام الموكلة إليكم والتحقق من الحضور اليومي بدقة.',
      type: 'announcement',
    ),
  ];

  /// The log lists the most recent sent notifications only (TAS-90).
  static const int _sentHistoryLimit = 50;

  Widget _sentLog(AppLocalizations l10n) {
    // Subscribed once, not on every build (TAS-90).
    return KeyedStreamBuilder<QuerySnapshot>(
      streamKey: _logTry,
      // TAS-268: non-global senders see only what they sent (the rules allow
      // reading own entries only). Sorted on the client so no
      // senderUid+createdAt index is needed.
      create: () => _isGlobalSender
          ? _db
                .collection('sent_notifications')
                .orderBy('createdAt', descending: true)
                .limit(_sentHistoryLimit)
                .snapshots()
          : _db
                .collection('sent_notifications')
                .where('senderUid', isEqualTo: widget.senderDelegate.uid)
                .limit(_sentHistoryLimit)
                .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          debugPrint('SendNotificationScreen: log failed: ${snapshot.error}');
          return Center(
            child: SingleChildScrollView(
              child: EmptyState(
                icon: Icons.cloud_off_rounded,
                title: l10n.sndLoadError,
                action: FilledButton.tonalIcon(
                  onPressed: () => setState(() => _logTry++),
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(l10n.retry),
                ),
              ),
            ),
          );
        }
        final waiting = snapshot.connectionState == ConnectionState.waiting;
        final docs = [...?snapshot.data?.docs]
          ..sort((a, b) => sentAtOf(b).compareTo(sentAtOf(a)));
        if (!waiting && docs.isEmpty) {
          return Center(
            child: SingleChildScrollView(
              child: EmptyState(
                icon: Icons.outbox_rounded,
                title: l10n.sndEmpty,
                message: l10n.sndEmptyHint,
              ),
            ),
          );
        }
        return SentNotificationsList(
          entries: waiting
              ? null
              : [for (final d in docs) d.data() as Map<String, dynamic>],
          showSender: _isGlobalSender,
          onResend: _resend,
        );
      },
    );
  }
}

class _Template {
  const _Template({
    required this.icon,
    required this.label,
    required this.title,
    required this.body,
    required this.type,
  });

  final IconData icon;
  final String label;
  final String title;
  final String body;
  final String type;
}

String _roleName(AppLocalizations l10n, String role) => switch (role) {
  'supervisor' => l10n.sndRoleSupervisors,
  'marketing' => l10n.sndRoleMarketing,
  'admin' => l10n.sndRoleAdmins,
  _ => l10n.sndRoleDelegates,
};

String _typeName(AppLocalizations l10n, String type) => switch (type) {
  'update' => l10n.sndTypeUpdate,
  'announcement' => l10n.sndTypeAnnouncement,
  _ => l10n.sndTypeAlert,
};

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(bottom: TashilSpacing.sm),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    ),
  );
}

/// The notification as it lands on a lock screen, following the form.
class _PhonePreview extends StatelessWidget {
  const _PhonePreview({
    required this.title,
    required this.body,
    required this.isUpdate,
  });

  final String title;
  final String body;
  final bool isUpdate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    final muted = scheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(l10n.sndPreview),
        Container(
          padding: const EdgeInsets.fromLTRB(
            TashilSpacing.lg,
            TashilSpacing.xl,
            TashilSpacing.lg,
            TashilSpacing.xxl,
          ),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(TashilRadius.extraLarge),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.sndPreviewHint,
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: muted),
              ),
              const SizedBox(height: TashilSpacing.lg),
              Card.filled(
                margin: EdgeInsets.zero,
                color: scheme.surface,
                child: Padding(
                  padding: const EdgeInsets.all(TashilSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: scheme.primary,
                            child: Icon(
                              Icons.notifications_rounded,
                              size: 16,
                              color: scheme.onPrimary,
                            ),
                          ),
                          const SizedBox(width: TashilSpacing.sm),
                          Expanded(
                            child: Text(
                              '${l10n.sndAppName} • ${l10n.sndNow}',
                              style: text.labelMedium?.copyWith(color: muted),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: TashilSpacing.sm),
                      Text(
                        title.isEmpty ? l10n.sndPreviewTitle : title,
                        style: text.titleSmall?.copyWith(
                          color: title.isEmpty ? muted : null,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: TashilSpacing.xs),
                      Text(
                        body.isEmpty ? l10n.sndPreviewBody : body,
                        style: text.bodyMedium?.copyWith(color: muted),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (isUpdate) ...[
                        const SizedBox(height: TashilSpacing.md),
                        // A picture of the button, not a button.
                        Text(
                          l10n.sndUpdateNow,
                          style: text.labelLarge?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What was sent: a table on a wide page, cards below it. Null [entries]
/// while they load.
@visibleForTesting
class SentNotificationsList extends StatelessWidget {
  const SentNotificationsList({
    super.key,
    required this.entries,
    required this.showSender,
    required this.onResend,
  });

  final List<Map<String, dynamic>>? entries;

  /// Global staff see every sender's entries; anyone else only their own.
  final bool showSender;
  final ValueChanged<Map<String, dynamic>> onResend;

  static String _title(AppLocalizations l10n, Map<String, dynamic> data) {
    final title = (data['title'] as String? ?? '').trim();
    return title.isEmpty ? l10n.sndUntitled : title;
  }

  /// The server stores the audience in Arabic; the fixed ones follow the
  /// app language, a name stays as it is.
  static String _to(AppLocalizations l10n, Map<String, dynamic> data) {
    final role = data['targetRole'] as String?;
    if (data['targetAudience'] == 'all') return l10n.sndAllApp;
    if (data['targetAudience'] == 'role' &&
        _SendNotificationScreenState._roles.contains(role)) {
      return _roleName(l10n, role!);
    }
    return (data['targetName'] as String? ?? '')
        .replaceAll(RegExp(r'\s*\(\+?\d+\)\s*'), '')
        .replaceFirst(RegExp(r'^(منظمة|شركة|رقم الهاتف):\s*'), '')
        .trim();
  }

  static DateTime? _at(Map<String, dynamic> data) {
    final t = data['createdAt'];
    return t is Timestamp ? t.toDate() : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final entries = this.entries;
    return SnackBarClearance(
      builder: (context, clearance) => LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= TashilSizes.mediumMax;
          if (!wide) return _cards(l10n, TashilSpacing.lg, clearance);
          return DesktopContent(
            maxWidth: DesktopContent.tableWidth,
            builder: (context, margin, width) =>
                entries == null || !DesktopTable.fits(context, width)
                ? _cards(l10n, margin, clearance)
                : _table(context, l10n, entries, margin, clearance),
          );
        },
      ),
    );
  }

  Widget _cards(AppLocalizations l10n, double margin, double clearance) {
    final entries = this.entries;
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        margin,
        TashilSpacing.lg,
        margin,
        TashilSpacing.lg + clearance,
      ),
      itemCount: entries?.length ?? 4,
      itemBuilder: (context, i) {
        if (entries == null) return const SummaryCardSkeleton();
        final data = entries[i];
        final at = _at(data);
        final sender = (data['senderName'] as String? ?? '').trim();
        return SummaryCard(
          key: ValueKey('sent_notification_$i'),
          icon: _typeIcon(data['type'] as String?),
          title: _title(l10n, data),
          titleMaxLines: 2,
          subtitle: data['body'] as String? ?? '',
          subtitleMaxLines: 2,
          labels: [_TypeLabel(type: data['type'] as String? ?? '')],
          facts: [
            SummaryFact(
              icon: Icons.groups_rounded,
              label: l10n.sndTo,
              value: _to(l10n, data),
            ),
            SummaryFact(
              icon: Icons.schedule_rounded,
              label: l10n.sndDate,
              value: at == null
                  ? l10n.sndNow
                  : '${dayLabelFormat(context, [at]).format(at)} • '
                        '${shortTime(context, at)}',
            ),
            if (showSender && sender.isNotEmpty)
              SummaryFact(
                icon: Icons.person_rounded,
                label: l10n.sndBy,
                value: sender,
              ),
          ],
          action: IconButton.filled(
            key: ValueKey('resend_notification_$i'),
            tooltip: l10n.sndResend,
            icon: const Icon(Icons.repeat_rounded),
            onPressed: () => onResend(data),
          ),
          onTap: () => _showDetails(context, data),
        );
      },
    );
  }

  Widget _table(
    BuildContext context,
    AppLocalizations l10n,
    List<Map<String, dynamic>> entries,
    double margin,
    double clearance,
  ) {
    final columns = [
      DesktopTableColumn(l10n.sndFieldTitle, flex: 5),
      DesktopTableColumn(l10n.sndType, flex: 2),
      DesktopTableColumn(l10n.sndTo, flex: 3),
      if (showSender) DesktopTableColumn(l10n.sndBy, flex: 2, showFrom: 960),
      DesktopTableColumn(l10n.sndDate, flex: 2),
      const DesktopTableColumn('', width: 168),
    ];
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        margin,
        TashilSpacing.xl,
        margin,
        TashilSpacing.xl + clearance,
      ),
      itemCount: entries.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return DesktopTableHeader(columns: columns);
        final data = entries[i - 1];
        final at = _at(data);
        return DesktopTableRow(
          key: ValueKey('sent_notification_${i - 1}'),
          columns: columns,
          last: i == entries.length,
          onTap: () => _showDetails(context, data),
          cells: [
            DesktopTableText(
              _title(l10n, data),
              detail: data['body'] as String? ?? '',
              strong: true,
            ),
            _TypeLabel(type: data['type'] as String? ?? ''),
            DesktopTableText(_to(l10n, data)),
            if (showSender)
              DesktopTableText((data['senderName'] as String? ?? '').trim()),
            if (at == null)
              DesktopTableText(l10n.sndNow)
            else
              DesktopTableText(
                dayLabelFormat(context, [at]).format(at),
                detail: shortTime(context, at),
              ),
            FilledButton.tonalIcon(
              key: ValueKey('resend_notification_${i - 1}'),
              onPressed: () => onResend(data),
              icon: const Icon(Icons.repeat_rounded),
              label: Text(
                l10n.sndResend,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showDetails(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final at = _at(data);
    final rows = [
      (l10n.sndFieldTitle, _title(l10n, data)),
      (l10n.sndFieldBody, data['body'] as String? ?? ''),
      (l10n.sndType, _typeName(l10n, data['type'] as String? ?? '')),
      (l10n.sndTo, _to(l10n, data)),
      (l10n.sndBy, (data['senderName'] as String? ?? '').trim()),
      (
        l10n.sndDate,
        at == null
            ? l10n.sndNow
            : '${dayLabelFormat(context, [at]).format(at)} • '
                  '${shortTime(context, at)}',
      ),
    ];
    final resend = await showTashilDialog<bool>(
      context: context,
      builder: (c) {
        final text = Theme.of(c).textTheme;
        final muted = Theme.of(c).colorScheme.onSurfaceVariant;
        return AlertDialog(
          title: Text(l10n.sndDetails),
          scrollable: true,
          content: SizedBox(
            width: 400,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (label, value) in rows)
                  if (value.isNotEmpty) ...[
                    Text(
                      label,
                      style: text.labelMedium?.copyWith(color: muted),
                    ),
                    Text(value, style: text.bodyLarge),
                    const SizedBox(height: TashilSpacing.md),
                  ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(l10n.closeAction),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(l10n.sndResend),
            ),
          ],
        );
      },
    );
    if (resend == true) onResend(data);
  }
}

IconData _typeIcon(String? type) => switch (type) {
  'update' => Icons.system_update_rounded,
  'announcement' => Icons.campaign_rounded,
  _ => Icons.notifications_active_rounded,
};

/// Each notification kind keeps its own role pair (TAS-387).
class _TypeLabel extends StatelessWidget {
  const _TypeLabel({required this.type});
  final String type;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (container, on) = switch (type) {
      'update' => (cs.primaryContainer, cs.onPrimaryContainer),
      'announcement' => (cs.tertiaryContainer, cs.onTertiaryContainer),
      _ => (cs.secondaryContainer, cs.onSecondaryContainer),
    };
    return SummaryLabel(
      _typeName(AppLocalizations.of(context)!, type),
      container: container,
      onContainer: on,
    );
  }
}

/// TAS-268: a clear message for a failed send (never the raw error).
@visibleForTesting
String sendNotificationErrorMessage(AppLocalizations l10n, Object error) {
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return l10n.sndErrDenied;
      case 'unavailable':
      case 'deadline-exceeded':
        return l10n.sndErrNetwork;
    }
  }
  return l10n.sndErrFailed;
}
