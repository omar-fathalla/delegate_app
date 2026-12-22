import 'package:delegate_app/features/help_videos/domain/help_video.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/core/services/app_version_gate.dart';
import 'package:delegate_app/core/widgets/device_lock_dialog.dart';
import 'package:delegate_app/core/services/push_notification_service.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/auth/domain/role_home.dart';
import 'package:delegate_app/features/hr/presentation/hr_shell_nav.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:go_router/go_router.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/messages/delegate_message_view.dart';
import 'package:delegate_app/config/routes/app_router.dart';
import 'package:delegate_app/features/auth/presentation/widgets/tashil_m3.dart';

import 'package:delegate_app/core/design/widgets/snackbars.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotionDurations.medium2, // short: M3 splash < 1s
    );
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: AppMotionCurves.standardDecelerate,
    );
    // Start animation after first frame renders (prevents jank)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.forward();
      _continueAfterVersionGate();
    });
  }

  /// TAS-66: wait (briefly) for the forced-update decision before the
  /// auto-login touches Firestore. A blocked build goes to the update page;
  /// a slow or failed fetch lets the app continue as before (fail-open).
  Future<void> _continueAfterVersionGate() async {
    await AppVersionGate.ready.timeout(
      AppVersionGate.splashWait,
      onTimeout: () {},
    );
    if (!mounted) return;
    if (AppVersionGate.isBlocked) {
      context.go(AppVersionGate.routePath);
      return;
    }
    // Trigger auto-login check using global AuthBloc
    context.read<AuthBloc>().add(CheckAutoLoginRequested());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthAuthenticated) {
          final delegate = state.delegate;
          // Web reload of an HR shell URL stays on that page (TAS-139).
          context.go(
            hrShellRestoreLocation(
              landingPathForRole(delegate.role),
              GoRouter.maybeOf(context)?.routeInformationProvider.value.uri,
            ),
            extra: delegate,
          );

          // تهيئة الإشعارات في الخلفية بعد اكتمال الانتقال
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
        } else if (state is AuthDeviceMismatchState) {
          context.go('/login');
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) {
              DeviceLockDialog.show(
                context,
                boundDeviceModel: state.boundDeviceModel,
                currentDeviceModel: state.currentDeviceModel,
                delegateName: state.delegate.fullName,
                delegate: state.delegate,
                signedOut: true,
                // TAS-736 review 1: no «حاول مرة أخرى» here. The bloc
                // already signed out and cleared the saved session, so a
                // retry would land on an empty login form. The login form
                // files the request (server login) and opens this dialog
                // again with «حاول مرة أخرى».
              );
            }
          });
        } else if (state is AuthUnauthenticated) {
          if (state.fromLogout) return;
          final message = state.message;
          final delegateBlocked =
              WebRuntimePolicy.isWeb &&
              (message == WebRuntimePolicy.delegateLoginWebMessage ||
                  message == WebRuntimePolicy.delegateLoginWebMessageEn);
          if (delegateBlocked) {
            context.go('/login?notice=delegate');
            return;
          }
          context.go('/login');
          final kind = state.messageKind;
          if (kind != null) {
            // TAS-449: held or signed out by the administration.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final nav = appRouter.routerDelegate.navigatorKey.currentContext;
              if (nav != null && nav.mounted) {
                showDelegateMessage(nav, kind, detail: state.detail);
              }
            });
            return;
          }
          if (message != null &&
              message.isNotEmpty &&
              message != AuthBloc.freshSignInMessage) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) {
                showTashilSnackBar(context, state.message!);
              }
            });
          }
        }
      },
      child: Theme(
        data: tashilAuthTheme(context),
        child: Builder(
          builder: (context) {
            final brand = kTashilBrandScheme;
            final text = Theme.of(context).textTheme;
            return Scaffold(
              backgroundColor: brand.primary,
              body: SizedBox(
                width: double.infinity,
                child: SafeArea(
                  child: Stack(
                    children: [
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const TashilLogoTile(size: 112),
                            const SizedBox(height: 12),
                            FadeTransition(
                              opacity: _fadeAnimation,
                              child: Column(
                                children: [
                                  Text(
                                    'تسهيل',
                                    style: text.headlineLarge?.copyWith(
                                      color: brand.onPrimary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    'تطبيق الموظفين',
                                    style: text.bodyLarge?.copyWith(
                                      color: brand.onPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      // §39: only when start-up takes longer than 1s, show the
                      // loading indicator below the logo (kept off-centre so the
                      // logo stays aligned with the native splash frame).
                      PositionedDirectional(
                        start: 0,
                        end: 0,
                        bottom: 120,
                        child: Center(
                          // TAS-349 (C-31): the kit indicator, contained so it
                          // reads on the primary splash (reduced motion
                          // handled inside the kit widget).
                          child: const DelayedLoadingIndicator(
                            key: Key('splash_loading_indicator'),
                            delay: Duration(seconds: 1),
                            contained: true,
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        start: 0,
                        end: 0,
                        bottom: 32,
                        child: TashilVersionText(color: brand.onPrimary),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
