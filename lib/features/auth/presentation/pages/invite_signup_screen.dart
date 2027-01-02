import 'dart:async';

import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/features/auth/data/invite_signup_api.dart';
import 'package:delegate_app/features/auth/domain/invite_signup.dart';
import 'package:delegate_app/features/auth/presentation/widgets/tashil_m3.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// TAS-1207: `/finish-signup?inviteId=…` opened in the app. A company
/// supervisor types a name and a password (and the code of a WhatsApp / SMS
/// invite). With the switch off, for a chain admin's or an old invite, or
/// while someone is signed in, the web page opens instead.
class InviteSignupScreen extends StatefulWidget {
  const InviteSignupScreen({
    super.key,
    required this.inviteId,
    this.api = const InviteSignupApi(),
    this.isEnabled = InviteAppSignupConfig.isEnabled,
    this.openWeb = openInviteWebPage,
  });

  final String inviteId;
  final InviteSignupApi api;
  final Future<bool> Function() isEnabled;
  final Future<bool> Function(Uri uri) openWeb;

  @override
  State<InviteSignupScreen> createState() => _InviteSignupScreenState();
}

/// In the app's own web view: the browser would hand a verified link straight
/// back to the app, in a loop.
Future<bool> openInviteWebPage(Uri uri) async {
  try {
    return await launchUrl(
      uri,
      mode: LaunchMode.inAppWebView,
      webViewConfiguration: const WebViewConfiguration(
        enableJavaScript: true,
        enableDomStorage: true,
      ),
    );
  } catch (_) {
    return false;
  }
}

enum _Step { loading, form, web, failed, done }

class _InviteSignupScreenState extends State<InviteSignupScreen> {
  static const _minPassword = 8;

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _code = TextEditingController();

  _Step _step = _Step.loading;
  SignupInvite? _invite;
  String? _reason;
  String? _codeChannel;
  bool _sendingCode = false;
  bool _saving = false;
  bool _hidden = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final c in [_name, _password, _confirm, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _step = _Step.loading;
      _reason = null;
    });
    if (widget.inviteId.isEmpty) return _fail('invite_not_found');
    if (!await widget.isEnabled() || await widget.api.hasSession()) {
      return _toWeb();
    }
    final SignupInvite? invite;
    try {
      invite = await widget.api.load(widget.inviteId);
    } catch (_) {
      return _fail('network');
    }
    if (!mounted) return;
    if (invite == null) return _fail('invite_not_found');
    if (!invite.inApp) return _toWeb();
    if (!invite.pending) return _fail('invite_not_pending');
    setState(() {
      _invite = invite;
      _step = _Step.form;
    });
  }

  void _fail(String reason) {
    if (!mounted) return;
    setState(() {
      _step = _Step.failed;
      _reason = reason;
    });
  }

  Future<void> _toWeb() async {
    if (!mounted) return;
    setState(() => _step = _Step.web);
    final opened = await widget.openWeb(InviteLinks.signup(widget.inviteId));
    if (!opened) _fail('network');
  }

  void _refused(Object error) {
    final e = error is InviteSignupException
        ? error
        : const InviteSignupException('generic');
    if (e.isFinal) return _fail(e.reason);
    if (mounted) setState(() => _reason = e.reason);
  }

  Future<void> _sendCode() async {
    if (_sendingCode) return;
    setState(() {
      _sendingCode = true;
      _reason = null;
    });
    try {
      final channel = await widget.api.sendCode(widget.inviteId);
      if (!mounted) return;
      _code.clear();
      setState(() => _codeChannel = channel);
    } catch (e) {
      _refused(e);
    } finally {
      if (mounted) setState(() => _sendingCode = false);
    }
  }

  Future<void> _save() async {
    final invite = _invite;
    if (invite == null || _saving || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _reason = null;
    });
    try {
      await widget.api.register(
        invite,
        name: _name.text.trim(),
        password: _password.text,
        code: _code.text.trim(),
      );
      if (mounted) setState(() => _step = _Step.done);
    } catch (e) {
      _refused(e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _message(AppLocalizations l10n, String reason) => switch (reason) {
    'invite_already_claimed' || 'invite_not_pending' => l10n.inviteErrorUsed,
    'invite_expired' ||
    'invite_invalid' ||
    'scope_deleting' ||
    'scope_not_found' => l10n.inviteErrorExpired,
    'invite_not_found' => l10n.inviteErrorNotFound,
    'code_wrong' => l10n.inviteErrorCodeWrong,
    'code_required' || 'code_expired' => l10n.inviteErrorCodeExpired,
    'code_locked' => l10n.inviteErrorCodeLocked,
    'rate_limited' => l10n.inviteErrorRateLimited,
    'phone_taken' => l10n.inviteErrorPhoneTaken,
    'weak_password' => l10n.inviteErrorWeakPassword,
    'send_failed' || 'channel_not_ready' => l10n.inviteErrorSendFailed,
    'sign_in_failed' => l10n.inviteErrorSignIn,
    'network' => l10n.inviteErrorNetwork,
    _ => l10n.inviteErrorGeneric,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Theme(
      data: tashilAuthTheme(context),
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.inviteSignupTitle)),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(TashilSpacing.lg),
            child: switch (_step) {
              _Step.loading => const Padding(
                padding: EdgeInsets.all(TashilSpacing.xxl),
                child: Center(child: TashilLoadingIndicator()),
              ),
              _Step.form => _form(l10n),
              _Step.web => _result(
                icon: Icons.open_in_new_rounded,
                text: l10n.inviteSignupWeb,
                action: l10n.inviteSignupOpenWeb,
                onAction: _toWeb,
              ),
              _Step.failed => _result(
                icon: Icons.error_outline_rounded,
                text: _message(l10n, _reason ?? ''),
                action: InviteSignupException(_reason ?? '').isFinal
                    ? null
                    : l10n.retry,
                onAction: _load,
              ),
              _Step.done => _result(
                key: const Key('invite_signup_done'),
                icon: Icons.check_circle_outline_rounded,
                title: l10n.inviteSignupDoneTitle,
                text: l10n.inviteSignupDone(Bidi.ltr(_invite!.phone)),
              ),
            },
          ),
        ),
      ),
    );
  }

  Widget _result({
    Key? key,
    required IconData icon,
    String? title,
    required String text,
    String? action,
    VoidCallback? onAction,
  }) => Builder(
    key: key,
    builder: (context) {
      final theme = Theme.of(context);
      final l10n = AppLocalizations.of(context)!;
      // `/` restores the session of someone who is signed in, else the login.
      final done = _step == _Step.done;
      final leave = done ? l10n.loginButton : l10n.inviteBackToApp;
      void onLeave() => context.go(done ? '/login' : '/');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: TashilSpacing.xxl),
          Icon(icon, size: 48, color: theme.colorScheme.primary),
          const SizedBox(height: TashilSpacing.lg),
          if (title != null) ...[
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: TashilSpacing.sm),
          ],
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: TashilSpacing.xxl),
          if (action != null) ...[
            FilledButton(onPressed: onAction, child: Text(action)),
            const SizedBox(height: TashilSpacing.sm),
            TextButton(onPressed: onLeave, child: Text(leave)),
          ] else
            FilledButton(onPressed: onLeave, child: Text(leave)),
        ],
      );
    },
  );

  Widget _form(AppLocalizations l10n) => Builder(
    builder: (context) {
      final theme = Theme.of(context);
      final invite = _invite!;
      const gap = SizedBox(height: TashilSpacing.lg);
      final sentBy = switch (_codeChannel) {
        null => null,
        'whatsapp' => l10n.inviteCodeSentWhatsApp,
        _ => l10n.inviteCodeSentSms,
      };
      final eye = IconButton(
        tooltip: _hidden ? l10n.showAction : l10n.hideAction,
        icon: Icon(
          _hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded,
        ),
        onPressed: () => setState(() => _hidden = !_hidden),
      );
      return Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (invite.company.isNotEmpty) ...[
              Text(
                l10n.inviteSignupIntro(invite.company),
                style: theme.textTheme.bodyLarge,
              ),
              gap,
            ],
            const RequiredFieldsNote(),
            TextFormField(
              key: const Key('invite_phone'),
              initialValue: invite.phone,
              readOnly: true,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: l10n.invitePhone),
            ),
            gap,
            if (invite.byPhone) ...[
              OutlinedButton(
                key: const Key('invite_send_code'),
                onPressed: _sendingCode ? null : _sendCode,
                child: Text(
                  _codeChannel == null
                      ? l10n.inviteSendCode
                      : l10n.inviteResendCode,
                ),
              ),
              if (sentBy != null) ...[
                const SizedBox(height: TashilSpacing.sm),
                Text(sentBy, style: theme.textTheme.bodyMedium),
              ],
              gap,
              TextFormField(
                key: const Key('invite_code'),
                controller: _code,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [LengthLimitingTextInputFormatter(6)],
                decoration: InputDecoration(labelText: '${l10n.inviteCode} *'),
                validator: (v) =>
                    RegExp(r'^[\d٠-٩]{6}$').hasMatch((v ?? '').trim())
                    ? null
                    : l10n.inviteCodeRequired,
              ),
              gap,
            ],
            TextFormField(
              key: const Key('invite_name'),
              controller: _name,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              decoration: InputDecoration(labelText: '${l10n.fullName} *'),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? l10n.inviteNameRequired : null,
            ),
            gap,
            TextFormField(
              key: const Key('invite_password'),
              controller: _password,
              obscureText: _hidden,
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: '${l10n.password} *',
                suffixIcon: eye,
              ),
              validator: (v) => (v ?? '').length < _minPassword
                  ? l10n.inviteErrorWeakPassword
                  : null,
            ),
            gap,
            TextFormField(
              key: const Key('invite_confirm'),
              controller: _confirm,
              obscureText: _hidden,
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: '${l10n.confirmPassword} *',
              ),
              validator: (v) =>
                  v == _password.text ? null : l10n.invitePasswordMismatch,
              onFieldSubmitted: (_) => _save(),
            ),
            if (_reason != null) ...[
              gap,
              Semantics(
                liveRegion: true,
                child: Text(
                  _message(l10n, _reason!),
                  key: const Key('invite_error'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
            const SizedBox(height: TashilSpacing.xxl),
            FilledButton(
              key: const Key('invite_save'),
              onPressed: _saving ? null : _save,
              child: Text(_saving ? l10n.inviteSaving : l10n.inviteSave),
            ),
          ],
        ),
      );
    },
  );
}
