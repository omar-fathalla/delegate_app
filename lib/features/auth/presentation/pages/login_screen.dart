import 'package:delegate_app/features/auth/domain/invite_signup.dart';
import 'package:delegate_app/features/auth/presentation/pages/invite_signup_screen.dart';
import 'package:delegate_app/features/help_videos/domain/help_video.dart';
import 'package:delegate_app/core/widgets/organization_selector_sheet.dart';
import 'package:delegate_app/core/services/firestore_cache_reset.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:async';
import 'package:delegate_app/core/config/app_env.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/auth/domain/role_home.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:delegate_app/core/services/push_notification_service.dart';
import 'package:delegate_app/features/auth/domain/delegate_login_validator.dart';
import 'package:delegate_app/features/auth/domain/phone_country.dart';
import 'package:delegate_app/core/widgets/phone_country_picker.dart';
import 'package:delegate_app/features/auth/presentation/auth_error_message.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/auth/presentation/widgets/totp_code_form.dart';
import 'package:delegate_app/features/auth/presentation/pages/delegate_phone_otp_view.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/main.dart';
import 'package:delegate_app/core/widgets/device_lock_dialog.dart';
import 'package:delegate_app/core/widgets/tashil_maestro_dev_semantics.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import 'package:flutter/semantics.dart';
import 'package:delegate_app/features/auth/presentation/widgets/tashil_m3.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/features/auth/presentation/widgets/web_hr_login_view.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:delegate_app/features/auth/data/staff_password_reset_api.dart';
import 'package:delegate_app/features/auth/domain/usecases/login.dart';
import 'package:delegate_app/core/messages/delegate_message_view.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';

import 'package:delegate_app/core/design/widgets/snackbars.dart';

/// SharedPreferences key for the last account type picked on login.
const kLoginModePrefKey = 'login_selected_mode';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  /// Phone width of the login sheet when shown in a wide browser window.
  static const double webMaxWidth = 480;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureNationalId = true;
  final _shakeKey = GlobalKey<ShakeState>();

  /// Login errors where «جرّب تاني» sends the same login again (TAS-562).
  static const _networkRetryCodes = {
    'no_network',
    'slow_network',
    'unavailable',
  };
  bool _rememberMe = false;
  // TAS-112: picked country of the phone field (Egypt by default).
  PhoneCountry _phoneCountry = PhoneCountry.egypt;
  bool _webDelegateNotice = false;
  bool _suppressWebError = false;
  LoginMode _mode = LoginMode.delegate;
  AutovalidateMode _autovalidate = AutovalidateMode.disabled;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _sheetSlide;
  // Submit choreography: 0 = form, 1 = sheet gone + logo centered + loader.
  late final AnimationController _submit = AnimationController(
    vsync: this,
    duration: M3Motion.medium4,
  );
  late final Animation<double> _submitCurve = CurvedAnimation(
    parent: _submit,
    curve: M3Motion.emphasizedAccel,
    reverseCurve: M3Motion.emphasizedDecel,
  );
  late final Animation<double> _logoCurve = CurvedAnimation(
    parent: _submit,
    curve: Curves.easeInOutCubicEmphasized,
  );

  @override
  void initState() {
    super.initState();
    // TAS-76: drop the previous session's Firestore cache (marked at logout)
    // before this login reads anything.
    if (!kIsWeb && sl.isRegistered<SharedPreferences>()) {
      unawaited(
        FirestoreCacheReset(prefs: sl<SharedPreferences>()).runIfPending(),
      );
    }
    // Entrance: sheet slides up 500ms emphasizedDecel (starts +100ms),
    // rows stagger 50ms each (fade + 16px rise, 200ms).
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: const Interval(0.1, 0.5, curve: M3Motion.standard),
    );
    _sheetSlide = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _animationController,
            curve: const Interval(
              100 / 900,
              600 / 900,
              curve: M3Motion.emphasizedDecel,
            ),
          ),
        );
    _phoneController.addListener(_onWebFieldEdited);
    _passwordController.addListener(_onWebFieldEdited);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyDelegateNotice();
      if (WebRuntimePolicy.isWeb) return;
      if (M3Motion.reduced(context)) {
        _animationController.value = 1;
      } else {
        _animationController.forward();
      }
    });
    _restoreMode();
  }

  void _onWebFieldEdited() {
    if (!mounted || !WebRuntimePolicy.isWeb || _suppressWebError) return;
    final state = context.read<AuthBloc>().state;
    if (!_webDelegateNotice && state is! AuthError) return;
    setState(() => _suppressWebError = true);
  }

  bool get _isStaff => _mode == LoginMode.staff;

  /// `/login?notice=delegate` is where the HR-shell guard sends a delegate
  /// who opened the system on web. Mobile still opens the delegate tab.
  /// Web keeps the staff form and shows a polite app-only notice.
  void _applyDelegateNotice() {
    String? notice;
    try {
      notice = GoRouterState.of(context).uri.queryParameters['notice'];
    } catch (_) {
      notice = null;
    }
    if (WebRuntimePolicy.isWeb) {
      final blocked = notice == 'delegate';
      if (_mode != LoginMode.staff || _webDelegateNotice != blocked) {
        setState(() {
          _mode = LoginMode.staff;
          _webDelegateNotice = blocked;
        });
      }
      return;
    }
    if (notice == 'delegate' && _mode != LoginMode.delegate) {
      setState(() => _mode = LoginMode.delegate);
    }
  }

  /// Delegate sign-in binds the calling device on the server, so it stays
  /// in the mobile app; the web tab only explains that.
  bool get _isWebDelegate => WebRuntimePolicy.isWeb && !_isStaff;

  String _delegateWebPolite(bool arabic) => arabic
      ? 'تسجيل الدخول وربط الجهاز متاح من تطبيق الجوال فقط.'
      : 'Sign-in and device binding are only available in the mobile app.';

  bool _isDelegateWebBlock(String? code, String message) =>
      code == 'delegate_web_app_only' ||
      message == WebRuntimePolicy.delegateLoginWebMessage ||
      message == WebRuntimePolicy.delegateLoginWebMessageEn;

  /// Web form-level message. Credential failures use the approved copy.
  /// Every other failure keeps the message the app already produces.
  String? _webFormMessage(AuthState state, AppLocalizations l10n, bool arabic) {
    if (state is AuthError && state.code != 'device_mismatch') {
      if (state.code == 'invalid_credentials') {
        return arabic
            ? 'رقم الجوال أو كلمة المرور غير صحيحة'
            : 'The mobile number or password is incorrect';
      }
      if (_isDelegateWebBlock(state.code, state.message)) {
        return _delegateWebPolite(arabic);
      }
      return localizedAuthError(l10n, message: state.message, code: state.code);
    }
    if (_webDelegateNotice) return _delegateWebPolite(arabic);
    return null;
  }

  void _restoreMode() {
    if (WebRuntimePolicy.isWeb) {
      _mode = LoginMode.staff;
      return;
    }
    try {
      final saved = sl<SharedPreferences>().getString(kLoginModePrefKey);
      if (saved == LoginMode.staff.name) _mode = LoginMode.staff;
    } catch (_) {}
  }

  void _setMode(LoginMode mode) {
    if (mode == _mode) return;
    setState(() {
      _mode = mode;
      _passwordController.clear();
      _obscurePassword = true;
      _autovalidate = AutovalidateMode.disabled;
    });
    try {
      sl<SharedPreferences>().setString(kLoginModePrefKey, mode.name);
    } catch (_) {}
  }

  @override
  void dispose() {
    _animationController.dispose();
    _submit.dispose();
    _phoneController.removeListener(_onWebFieldEdited);
    _passwordController.removeListener(_onWebFieldEdited);
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // Removed hardcoded color constants in favor of M3 ColorScheme

  @override
  Widget build(BuildContext context) {
    // Mobile keeps the account-type switch. Web does not render it.
    if (!WebRuntimePolicy.isWeb) {
      assert(WebRuntimePolicy.loginKeepsModeTabs);
    }
    return Theme(
      data: tashilAuthTheme(context),
      child: Builder(builder: _buildThemed),
    );
  }

  Widget _buildThemed(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isArabic = localeProvider.isArabic;
    final colorScheme = Theme.of(context).colorScheme;
    final brand = kTashilBrandScheme;

    return Scaffold(
      backgroundColor: WebRuntimePolicy.isWeb
          ? colorScheme.surface
          : brand.primary,
      resizeToAvoidBottomInset: true,
      body: BlocConsumer<AuthBloc, AuthState>(
        listener: (context, state) =>
            _onAuthState(context, state, l10n, colorScheme),
        builder: (context, state) {
          if (state is AuthMfaRequired) {
            final bloc = context.read<AuthBloc>();
            return TotpLoginView(
              onSubmit: state.challenge.resolve,
              onVerified: () => bloc.add(const MfaVerified()),
              onCancel: () => bloc.add(const MfaCancelled()),
            );
          }
          if (state is AuthPhoneOtpRequired) {
            return ColoredBox(
              color: colorScheme.surface,
              child: DelegatePhoneOtpView(phoneE164: state.e164Phone),
            );
          }
          final loading = state is AuthLoading;
          if (WebRuntimePolicy.isWeb) {
            final message = _suppressWebError
                ? null
                : _webFormMessage(state, l10n, isArabic);
            return WebHrLoginView(
              formKey: _formKey,
              shakeKey: _shakeKey,
              phoneController: _phoneController,
              phoneCountry: _phoneCountry,
              onPhoneCountryChanged: (c) => setState(() => _phoneCountry = c),
              passwordController: _passwordController,
              obscurePassword: _obscurePassword,
              rememberMe: _rememberMe,
              loading: loading,
              autovalidateMode: _autovalidate,
              formError: message,
              credentialError:
                  message != null &&
                  state is AuthError &&
                  state.code == 'invalid_credentials',
              delegateNotice: message == _delegateWebPolite(isArabic),
              isArabic: isArabic,
              onToggleObscure: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              onToggleRemember: () =>
                  setState(() => _rememberMe = !_rememberMe),
              onSubmit: () => _submitLogin(context),
              onForgot: () => _forgotPassword(context, isArabic),
              onSupport: () => _launchPhoneDialer(l10n.contactNumber),
              onSupportWhatsApp: () => _launchWhatsApp(l10n.contactNumber),
              onLanguage: () => localeProvider.toggleLocale(),
            );
          }
          return LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 680;
              final headerHeight = compact
                  ? 176.0
                  : (constraints.maxHeight * 0.27).clamp(200.0, 250.0);
              final header = _buildHeader(
                context,
                isArabic,
                headerHeight,
                compact,
              );
              final formRows = _buildFormRows(
                context,
                state,
                l10n,
                isArabic,
                loading,
              );
              final bottom = _buildBottom(context, l10n, isArabic, loading);

              // Grouped sections on an 8dp rhythm. Leftover height is shared
              // evenly between the groups (Spacers); the button stays at the
              // bottom on tall screens and everything scrolls when it can't fit.
              final sheetBody = CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: SafeArea(
                      top: false,
                      minimum: EdgeInsets.fromLTRB(
                        16,
                        compact ? 24 : 32,
                        16,
                        12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          formRows[0], // (1) title + subtitle
                          const SizedBox(height: 24),
                          const Spacer(),
                          formRows[1], // (2) account type
                          const SizedBox(height: 32),
                          const Spacer(),
                          formRows[2], // (3) fields
                          const SizedBox(height: 8),
                          formRows[3], // (4) remember me + forgot password
                          const SizedBox(height: 24),
                          const Spacer(),
                          ...bottom, // (5) login + support + version
                        ],
                      ),
                    ),
                  ),
                ],
              );

              final reduce = M3Motion.reduced(context);
              final sheet = SlideTransition(
                position: _sheetSlide,
                child: Material(
                  color: colorScheme.surface,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: sheetBody,
                ),
              );
              return Stack(
                children: [
                  Positioned.fill(
                    child: Column(
                      children: [
                        SizedBox(
                          height:
                              headerHeight + MediaQuery.paddingOf(context).top,
                        ),
                        Expanded(
                          child: reduce
                              ? FadeTransition(
                                  opacity: ReverseAnimation(_submit),
                                  child: sheet,
                                )
                              : SlideTransition(
                                  position: Tween<Offset>(
                                    begin: Offset.zero,
                                    end: const Offset(0, 1.05),
                                  ).animate(_submitCurve),
                                  child: sheet,
                                ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: AnimatedBuilder(
                      animation: _logoCurve,
                      builder: (context, child) {
                        final t = _logoCurve.value;
                        final dy = reduce
                            ? 0.0
                            : (constraints.maxHeight / 2 -
                                      (MediaQuery.paddingOf(context).top +
                                          headerHeight / 2)) *
                                  t;
                        return Transform.translate(
                          offset: Offset(0, dy),
                          child: child,
                        );
                      },
                      child: header,
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// Fade + 16px rise for the i-th sheet row (50ms stagger).
  Widget _row(int i, Widget child) {
    final start = (300 + 50 * i) / 900;
    final end = (start + 200 / 900).clamp(0.0, 1.0);
    final anim = CurvedAnimation(
      parent: _animationController,
      curve: Interval(
        start.clamp(0.0, 1.0),
        end,
        curve: M3Motion.emphasizedDecel,
      ),
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (_, c) => Opacity(
        opacity: anim.value,
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - anim.value)),
          child: c,
        ),
      ),
      child: child,
    );
  }

  Widget _buildHeader(
    BuildContext context,
    bool isArabic,
    double height,
    bool compact,
  ) {
    final brand = kTashilBrandScheme;
    final text = Theme.of(context).textTheme;
    return SizedBox(
      height: height + MediaQuery.paddingOf(context).top,
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ScaleTransition(
                    scale: Tween<double>(
                      begin: 1,
                      end: M3Motion.reduced(context)
                          ? 1
                          : (compact ? 1.6 : 1.3),
                    ).animate(_logoCurve),
                    child: TashilLogoTile(size: compact ? 56 : 80),
                  ),
                  const SizedBox(height: 8),
                  Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      FadeTransition(
                        opacity: ReverseAnimation(_submit),
                        child: FadeTransition(
                          opacity: _fadeAnimation,
                          child: Column(
                            children: [
                              Text(
                                AppLocalizations.of(context)!.appTitle,
                                style: text.headlineMedium?.copyWith(
                                  color: brand.onPrimary,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                ),
                              ),
                              if (!compact)
                                Text(
                                  AppLocalizations.of(context)!.delegateApp,
                                  style: text.bodyMedium?.copyWith(
                                    color: brand.onPrimary.withValues(
                                      alpha: 0.85,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: FadeTransition(
                          key: const ValueKey('login_submit_loader'),
                          opacity: CurvedAnimation(
                            parent: _submit,
                            curve: const Interval(0.5, 1),
                          ),
                          child: SizedBox.square(
                            dimension: 40,
                            child: AnimatedBuilder(
                              animation: _submit,
                              builder: (_, _) => _submit.isDismissed
                                  ? const SizedBox.shrink()
                                  : CircularProgressIndicator(
                                      color: brand.onPrimary,
                                      strokeWidth: 4,
                                      strokeCap: StrokeCap.round,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            PositionedDirectional(
              top: 4,
              end: 16,
              child: FadeTransition(
                opacity: ReverseAnimation(_submit),
                child: FadeTransition(
                  opacity: _fadeAnimation,
                  child: OutlinedButton.icon(
                    key: const ValueKey('login_language_toggle'),
                    onPressed: () => localeProvider.toggleLocale(),
                    icon: const Icon(Icons.language_rounded, size: 18),
                    label: Text(isArabic ? 'English' : 'العربية'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: brand.onPrimary,
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      side: BorderSide(color: brand.onPrimary),
                      shape: const StadiumBorder(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildFormRows(
    BuildContext context,
    AuthState state,
    AppLocalizations l10n,
    bool isArabic,
    bool loading,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    var i = 0;
    return [
      _row(
        i++,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.loginButton,
              style: text.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              key: const ValueKey('login_mode_helper'),
              _isStaff
                  ? AppLocalizations.of(context)!.loginSubtitleStaff
                  : AppLocalizations.of(context)!.loginSubtitleDelegate,
              style: text.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      _row(
        i++,
        // TAS-349 (C-06): 2 exclusive options = connected ButtonGroup from
        // the kit. The `group_item_<mode>` keys stay for tests and patrol.
        ButtonGroup<LoginMode>(
          key: const ValueKey('login_mode_switch'),
          variant: ButtonGroupVariant.connected,
          size: ButtonGroupSize.m,
          expand: true,
          selected: {_mode},
          onSelectionChanged: loading ? null : (v) => _setMode(v.first),
          items: [
            ButtonGroupItem(
              key: ValueKey('group_item_${LoginMode.delegate}'),
              value: LoginMode.delegate,
              label: AppLocalizations.of(context)!.roleDelegate,
              icon: Icons.badge_outlined,
            ),
            ButtonGroupItem(
              key: ValueKey('group_item_${LoginMode.staff}'),
              value: LoginMode.staff,
              label: AppLocalizations.of(context)!.staffLabel,
              icon: Icons.admin_panel_settings_outlined,
            ),
          ],
        ),
      ),
      _row(
        i++,
        _isWebDelegate
            ? _buildWebDelegateNotice(context, isArabic)
            : Shake(
                key: _shakeKey,
                child: Form(
                  key: _formKey,
                  autovalidateMode: _autovalidate,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _buildFields(context, l10n, isArabic, loading),
                    ),
                  ),
                ),
              ),
      ),
      _row(
        i++,
        _isWebDelegate
            ? const SizedBox.shrink()
            : Row(
                children: [
                  // Compact: checkbox, 8dp, label; whole row tappable, 48dp min.
                  InkWell(
                    key: const ValueKey('login_remember_me'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _rememberMe = !_rememberMe),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Semantics(
                              label: l10n.rememberMe,
                              child: Checkbox(
                                value: _rememberMe,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                                onChanged: (v) =>
                                    setState(() => _rememberMe = v ?? false),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              l10n.rememberMe,
                              style: text.bodyLarge?.copyWith(
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (_isStaff)
                    TextButton(
                      key: const ValueKey('login_forgot_password'),
                      onPressed: loading
                          ? null
                          : () => _forgotPassword(context, isArabic),
                      child: Text(
                        AppLocalizations.of(context)!.forgotPasswordQ,
                      ),
                    ),
                ],
              ),
      ),
    ];
  }

  List<Widget> _buildFields(
    BuildContext context,
    AppLocalizations l10n,
    bool isArabic,
    bool loading,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final fieldStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(
      color: colorScheme.onSurface,
      letterSpacing: 1,
    );
    final eyeColor = colorScheme.onSurfaceVariant;
    return [
      TextFormField(
        key: const ValueKey('login_phone'),
        controller: _phoneController,
        keyboardType: TextInputType.phone,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹]')),
          LengthLimitingTextInputFormatter(11),
        ],
        // TAS-349 (C-08): a character counter whenever there is a limit.
        maxLength: 11,
        textInputAction: TextInputAction.next,
        autocorrect: false,
        enableSuggestions: false,
        autofillHints: const [AutofillHints.telephoneNumber],
        textDirection: TextDirection.ltr,
        // TAS-742: digits start right after the country code, on the left.
        textAlign: TextAlign.left,
        style: fieldStyle,
        decoration: _inputDecoration(
          label: l10n.mobileNumber,
          helper: AppLocalizations.of(context)!.phoneHelper,
          colorScheme: colorScheme,
          // TAS-112: the country code is picked, not typed. TAS-742: it sits
          // on the left in Arabic and English (suffix in RTL, prefix in LTR).
          leftIcon: PhoneCountryPicker(
            value: _phoneCountry,
            enabled: !loading,
            onLeft: true,
            onChanged: (c) => setState(() => _phoneCountry = c),
          ),
          isRtl: Directionality.of(context) == TextDirection.rtl,
        ),
        validator: (value) => validateLoginPhone(
          composePhone(_phoneCountry, value ?? ''),
          emptyMessage: l10n.enterMobileNumber,
          invalidMessage: l10n.invalidMobileNumber,
        ),
      ),
      const SizedBox(height: 16),
      if (!_isStaff)
        TextFormField(
          key: const ValueKey('login_national_id'),
          controller: _passwordController,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹]')),
            LengthLimitingTextInputFormatter(delegateIdMaxDigits),
          ],
          maxLength: delegateIdMaxDigits,
          // Egyptian IDs are 14 digits; only an Emirates ID (784…) is 15,
          // so the counter shows /14 unless the typed ID starts with 784.
          buildCounter:
              (
                context, {
                required currentLength,
                required isFocused,
                required maxLength,
              }) => Text(
                '$currentLength/${delegateIdDisplayLength(_passwordController.text)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          obscureText: _obscureNationalId,
          onFieldSubmitted: (_) => _submitLogin(context),
          textDirection: TextDirection.ltr,
          // TAS-742: digits read left to right, like the phone field.
          textAlign: TextAlign.left,
          style: fieldStyle,
          decoration: _inputDecoration(
            label: l10n.nationalIdNumber,
            helper: AppLocalizations.of(context)!.nationalIdHelper,
            colorScheme: colorScheme,
            suffixIcon: IconButton(
              key: const ValueKey('login_national_id_eye'),
              tooltip: _obscureNationalId
                  ? AppLocalizations.of(context)!.showAction
                  : AppLocalizations.of(context)!.hideAction,
              icon: Icon(
                _obscureNationalId
                    ? Icons.visibility_rounded
                    : Icons.visibility_off_rounded,
                color: eyeColor,
              ),
              onPressed: () =>
                  setState(() => _obscureNationalId = !_obscureNationalId),
            ),
          ),
          validator: (value) => validateDelegateNationalId(
            value,
            emptyMessage: l10n.enterNationalId,
            invalidMessage: l10n.invalidNationalId,
          ),
        )
      else
        TextFormField(
          key: const ValueKey('login_staff_password'),
          controller: _passwordController,
          keyboardType: TextInputType.visiblePassword,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: const [AutofillHints.password],
          onFieldSubmitted: (_) => _submitLogin(context),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.right,
          obscureText: _obscurePassword,
          style: fieldStyle,
          decoration: _inputDecoration(
            label: AppLocalizations.of(context)!.password,
            colorScheme: colorScheme,
            suffixIcon: IconButton(
              tooltip: _obscurePassword
                  ? AppLocalizations.of(context)!.showAction
                  : AppLocalizations.of(context)!.hideAction,
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: eyeColor,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
          validator: (value) => validateStaffPassword(
            value,
            emptyMessage: AppLocalizations.of(context)!.enterPassword2,
          ),
        ),
    ];
  }

  List<Widget> _buildBottom(
    BuildContext context,
    AppLocalizations l10n,
    bool isArabic,
    bool loading,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final reduce = M3Motion.reduced(context);
    return [
      Semantics(
        liveRegion: loading,
        label: loading ? AppLocalizations.of(context)!.signingIn : null,
        child: ConstrainedBox(
          // min 52dp; grows with large text scales instead of clipping.
          constraints: const BoxConstraints(minHeight: 52),
          // Maestro id: "تسجيل الدخول" is also the form title above.
          child: tashilMaestroDevSemantics(
            identifier: 'tashil_login_submit_button',
            button: true,
            child: FilledButton(
              key: const ValueKey('login_submit'),
              // IgnorePointer keeps the primary colour while loading (spec §3).
              onPressed: _isWebDelegate ? null : () => _submitLogin(context),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                // The app theme's FilledButton padding is vertical 16, which in
                // a 52dp box left only 20dp for Cairo's ~27dp line and clipped
                // the label. Keep vertical padding small and centre the label.
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                alignment: Alignment.center,
                foregroundColor: colorScheme.onPrimary,
                backgroundColor: colorScheme.primary,
                shape: const StadiumBorder(),
                textStyle: Theme.of(context).textTheme.titleSmall,
              ),
              child: IgnorePointer(
                ignoring: loading,
                child: AnimatedSwitcher(
                  duration: reduce ? Duration.zero : M3Motion.short4,
                  switchInCurve: M3Motion.emphasizedDecel,
                  switchOutCurve: M3Motion.emphasizedAccel,
                  child: loading
                      ? SizedBox.square(
                          key: const ValueKey('login_loading'),
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: colorScheme.onPrimary,
                          ),
                        )
                      : Text(
                          l10n.loginButton,
                          key: const ValueKey('login_label'),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.visible,
                          style: TextStyle(color: colorScheme.onPrimary),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 4),
      TextButton(
        key: const ValueKey('login_support_button'),
        onPressed: () => _launchPhoneDialer(l10n.contactNumber),
        child: Text(AppLocalizations.of(context)!.contactSupport),
      ),
      TashilVersionText(
        color: colorScheme.onSurfaceVariant,
        isArabic: isArabic,
      ),
      if (AppEnv.showDevUi)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'GIT_SHA=${AppEnv.gitSha.isEmpty ? 'unset' : AppEnv.gitSha}',
            key: const ValueKey('login_git_sha'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
    ];
  }

  void _onAuthState(
    BuildContext context,
    AuthState state,
    AppLocalizations l10n,
    ColorScheme colorScheme,
  ) {
    if (WebRuntimePolicy.isWeb &&
        (state is AuthLoading || state is AuthError) &&
        _suppressWebError) {
      setState(() => _suppressWebError = false);
    }
    // TAS-562: `!isDismissed`, not `value > 0`. An error that comes back
    // before the first animation tick (no network) still finds value 0 with
    // the status `forward`; the old check skipped the reverse and the loader
    // stayed for good. On the web `forward` never runs, so nothing changes.
    if (state is! AuthLoading &&
        state is! AuthAuthenticated &&
        !_submit.isDismissed) {
      // Failure / extra step: bring the form back, then shake on error.
      final isError = state is AuthError || state is AuthDeviceMismatchState;
      _submit.reverse().then((_) {
        if (mounted && isError) _shakeKey.currentState?.shake();
      });
    }
    if (state is AuthDeviceMismatchState) {
      DeviceLockDialog.show(
        context,
        boundDeviceModel: state.boundDeviceModel,
        currentDeviceModel: state.currentDeviceModel,
        delegateName: state.delegate.fullName,
        delegate: state.delegate,
        // TAS-736: once the supervisor approves, log in again from here.
        onRetry: () {
          if (mounted) _submitLogin(this.context);
        },
      );
    } else if (state is AuthError) {
      final delegateMessage = delegateMessageForAuthCode(state.code);
      if (state.code == 'device_mismatch') {
        DeviceLockDialog.show(
          context,
          requestAlreadyFiled: true,
          mismatch: state.deviceMismatch,
          // TAS-736: the request is filed; once it is approved the same
          // login goes through, so this is the way out of the dialog.
          onRetry: () {
            if (mounted) _submitLogin(this.context);
          },
        );
      } else if (!WebRuntimePolicy.isWeb &&
          !_isStaff &&
          delegateMessage != null) {
        // TAS-449: the delegate gets the cause, the fix and a button.
        showDelegateMessage(
          context,
          delegateMessage,
          problemCode: state.code == 'unexpected' ? state.message : null,
          // TAS-562: «جرّب تاني» sends the same login again when the network
          // was the problem; for other messages it only closes (the delegate
          // fixes the form first).
          onRetry: _networkRetryCodes.contains(state.code)
              ? () {
                  if (mounted) _submitLogin(this.context);
                }
              : null,
        );
      } else if (!WebRuntimePolicy.isWeb) {
        showTashilSnackBar(
          context,
          localizedAuthError(l10n, message: state.message, code: state.code),
        );
      }
    } else if (state is AuthOrganizationSelectionRequired) {
      _showOrganizationSelector(context, state.delegates, state.rememberMe);
    } else if (state is AuthAuthenticated) {
      final delegate = state.delegate;
      debugPrint(
        '🚀 LoginScreen: AuthAuthenticated received! name=${delegate.fullName}, role=${delegate.role}, uid=${delegate.uid}',
      );
      try {
        final path = landingPathForRole(delegate.role);
        debugPrint('🚀 LoginScreen: Navigating to $path');
        context.go(path, extra: delegate);
      } catch (e, stack) {
        debugPrint('❌ Navigation Error in LoginScreen: $e\n$stack');
      }

      // تهيئة الإشعارات في الخلفية بعد اكتمال الانتقال لتجنب تجميد الواجهة أو قفل حوار الأذونات
      Future.delayed(const Duration(milliseconds: 1500), () {
        sl<PushNotificationService>()
            .initialize(
              delegate.uid,
              helpAudience: HelpAudience.of(delegate.role),
            )
            .catchError((e) {
              debugPrint('FCM Init Error: $e');
            });
      });
    }
  }

  // ---- Helper: Submit Login ----
  void _submitLogin(BuildContext context) {
    if (BlocProvider.of<AuthBloc>(context).state is AuthLoading) return;
    if (_isWebDelegate) return;

    if (_formKey.currentState!.validate()) {
      FocusScope.of(context).unfocus();
      if (!WebRuntimePolicy.isWeb) _submit.forward();
      BlocProvider.of<AuthBloc>(context).add(
        LoginRequested(
          phoneNumber: composePhone(_phoneCountry, _phoneController.text),
          password: _passwordController.text,
          rememberMe: _rememberMe,
          mode: WebRuntimePolicy.isWeb ? LoginMode.staff : _mode,
        ),
      );
    } else {
      // Submit failure only: shake + haptic + announce + focus first invalid.
      _shakeKey.currentState?.shake();
      HapticFeedback.heavyImpact();
      final isArabic = localeProvider.isArabic;
      SemanticsService.sendAnnouncement(
        View.of(context),
        AppLocalizations.of(context)!.checkHighlightedFields,
        isArabic ? TextDirection.rtl : TextDirection.ltr,
      );
      if (_autovalidate != AutovalidateMode.onUserInteraction) {
        setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
      }
    }
  }

  Widget _buildWebDelegateNotice(BuildContext context, bool isArabic) {
    final colorScheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      key: const ValueKey('login_web_delegate_notice'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.phone_android_rounded,
            color: colorScheme.onSecondaryContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isArabic
                      ? WebRuntimePolicy.delegateLoginWebMessage
                      : WebRuntimePolicy.delegateLoginWebMessageEn,
                  style: text.titleSmall?.copyWith(
                    color: colorScheme.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isArabic
                      ? 'تسجيل الحضور والتتبع المباشر والإشعارات متاحة من تطبيق تسهيل على الموبايل فقط. المشرفون والموظفون الإداريون يدخلون من تبويب "موظف إداري".'
                      : 'Check-in, live tracking and notifications are only available in the Tashil mobile app. Supervisors and staff use the "Staff" tab.',
                  style: text.bodyMedium?.copyWith(
                    color: colorScheme.onSecondaryContainer,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- Helper: Forgot password (staff only) ----
  Future<void> _forgotPassword(BuildContext context, bool isArabic) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    String? email;
    final phone = composePhone(_phoneCountry, _phoneController.text);
    if (phone.isNotEmpty) {
      // TAS-20: with a phone, the server sends the Tashil reset email.
      final outcome = await StaffPasswordResetApi().request(phone);
      if (!context.mounted) return;
      if (outcome != StaffResetOutcome.invalidPhone) {
        // TAS-1207: an account without an email gets a code for the web page.
        final sent = outcome == StaffResetOutcome.sent;
        showTashilSnackBarOn(
          messenger,
          switch (outcome) {
            StaffResetOutcome.failed => l10n.resetLinkFailed,
            // TAS-1035: App Check rejected the request.
            StaffResetOutcome.appCheck => l10n.appCheckRejected,
            StaffResetOutcome.sent ||
            StaffResetOutcome.invalidPhone => l10n.resetSentLinkOrCode,
          },
          actionLabel: sent ? l10n.resetHaveCode : null,
          onAction: sent
              ? () => unawaited(openInviteWebPage(InviteLinks.phoneReset))
              : null,
        );
        return;
      }
    }
    if (phone.isNotEmpty) {
      try {
        final ds = sl<AuthRemoteDataSource>();
        if (ds is AuthRemoteDataSourceImpl) {
          email = await ds.lookupStaffEmail(phone);
        }
      } catch (_) {}
    }
    if (!context.mounted) return;
    final entered = await _askResetEmail(context, isArabic, prefill: email);
    if (entered == null || !context.mounted) return;
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: entered);
      showTashilSnackBarOn(messenger, l10n.resetLinkSentIfRegistered);
    } catch (_) {
      showTashilSnackBarOn(messenger, l10n.resetLinkFailed);
    }
  }

  Future<String?> _askResetEmail(
    BuildContext context,
    bool isArabic, {
    String? prefill,
  }) {
    final controller = TextEditingController(text: prefill ?? '');
    final key = GlobalKey<FormState>();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.lock_reset_rounded),
        title: Text(AppLocalizations.of(context)!.forgotPassword),
        content: Form(
          key: key,
          child: TextFormField(
            controller: controller,
            keyboardType: TextInputType.emailAddress,
            textDirection: TextDirection.ltr,
            autofocus: prefill == null,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.emailLabel,
              prefixIcon: const Icon(Icons.alternate_email_rounded),
            ),
            validator: (v) {
              final t = (v ?? '').trim();
              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) {
                return AppLocalizations.of(context)!.invalidEmail2;
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () {
              if (key.currentState!.validate()) {
                Navigator.pop(dialogContext, controller.text.trim());
              }
            },
            child: Text(AppLocalizations.of(context)!.sendLink),
          ),
        ],
      ),
    );
  }

  // ---- Helper: Open a WhatsApp chat with support (web login, TAS-188) ----
  Future<void> _launchWhatsApp(String phoneNumber) async {
    final e164 = egyptianPhoneToE164(phoneNumber);
    if (e164 == null) return;
    final uri = Uri.parse('https://wa.me/${e164.substring(1)}');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  // ---- Helper: Launch Phone Dialer ----
  Future<void> _launchPhoneDialer(String phoneNumber) async {
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri.parse('tel:$cleanPhone');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {}
    } catch (_) {}
  }

  // ---- Helper: Input decoration (outlined, floating label + helper) ----
  InputDecoration _inputDecoration({
    required String label,
    String? helper,
    required ColorScheme colorScheme,
    Widget? suffixIcon,
    Widget? leftIcon,
    bool isRtl = false,
  }) {
    // [leftIcon] is drawn on the physical left in both directions.
    final Widget? prefix = isRtl ? null : leftIcon;
    final Widget? suffix = isRtl && leftIcon != null ? leftIcon : suffixIcon;
    return InputDecoration(
      labelText: label,
      helperText: helper,
      helperStyle: TextStyle(color: colorScheme.onSurfaceVariant),
      filled: false,
      border: const OutlineInputBorder(),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: colorScheme.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: colorScheme.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderSide: BorderSide(color: colorScheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderSide: BorderSide(color: colorScheme.error, width: 2),
      ),
      prefixIcon: prefix,
      suffixIcon: suffix,
    );
  }

  // ---- Helper: Organization Selection Bottom Sheet ----
  void _showOrganizationSelector(
    BuildContext blocContext,
    List<Delegate> delegates,
    bool rememberMe,
  ) {
    final colorScheme = Theme.of(blocContext).colorScheme;

    showModalBottomSheet(
      context: blocContext,
      isScrollControlled: true,
      // TAS-438: background, corners and clipping from bottomSheetTheme; a
      // mandatory sheet, so no drag and no handle.
      isDismissible: false,
      enableDrag: false,
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) {
        final sorted = sortedByOrganizationName(
          delegates,
          (Delegate d) => d.organizationName,
        );
        return OrganizationSelectorSheet(
          itemCount: sorted.length,
          itemBuilder: (_, i) => _buildOrgCard(
            blocContext,
            sheetContext: sheetContext,
            delegate: sorted[i],
            rememberMe: rememberMe,
          ),
          header: [
            Text(
              AppLocalizations.of(context)!.selectOrganization,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(color: colorScheme.onSurface),
            ),
            const SizedBox(height: 8),
            Text(
              AppLocalizations.of(context)!.multipleOrgsChoose,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }

  Widget _buildOrgCard(
    BuildContext blocContext, {
    required BuildContext sheetContext,
    required Delegate delegate,
    required bool rememberMe,
  }) {
    // TAS-438: shared m3-kit card (also used by the HR web login).
    return OrganizationCard(
      organizationName: delegate.organizationName,
      companyName: delegate.companyName,
      onTap: () {
        // أغلق الـ bottom sheet باستخدام context الخاص به
        Navigator.pop(sheetContext);
        // انتظر frame واحد حتى يُغلق الـ bottom sheet تماماً
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          BlocProvider.of<AuthBloc>(blocContext).add(
            OrganizationSelected(delegate: delegate, rememberMe: rememberMe),
          );
        });
      },
    );
  }
}
