import 'package:delegate_app/features/help_videos/presentation/help_videos_cubit.dart';
import 'package:delegate_app/features/help_videos/presentation/pages/help_videos_page.dart';
import 'package:delegate_app/core/services/push_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/config/routes/route_not_found_screen.dart';
import 'package:delegate_app/config/routes/role_route_guard.dart';
import 'package:delegate_app/features/auth/domain/invite_signup.dart';
import 'package:delegate_app/features/auth/presentation/pages/invite_signup_screen.dart';
import 'package:delegate_app/features/auth/presentation/pages/login_screen.dart';
import 'package:delegate_app/features/auth/presentation/pages/splash_screen.dart';
import 'package:delegate_app/core/services/app_version_gate.dart';
import 'package:delegate_app/features/update/presentation/pages/update_required_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/presentation/pages/user_profile_screen.dart';
import 'package:delegate_app/features/profile/presentation/pages/profile_screen.dart';
import 'package:delegate_app/features/profile/presentation/bloc/profile_bloc.dart';
// TAS-528: role shells come through role_shells.dart (deferred on web);
// never import a shell screen here, or it lands back in main.dart.js.
import 'package:delegate_app/config/routes/role_shells/role_shells.dart';
import 'package:delegate_app/web/admin_desktop/admin_desktop_shell_routing.dart';
import 'package:delegate_app/web/hr_system/web_hr_system_redirect_web.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/admin/presentation/pages/branch_details_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/company_details_screen.dart';
import 'package:delegate_app/features/admin/data/models/branch_model.dart';
import 'package:delegate_app/features/admin/domain/entities/company.dart';
import 'package:delegate_app/features/auth/domain/role_home.dart';
import 'package:delegate_app/features/hr/presentation/hr_shell_access_gate.dart';
import 'package:delegate_app/features/hr/presentation/hr_shell_nav.dart';
import 'package:delegate_app/features/settings/presentation/pages/privacy_policy_screen.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_loader_screen.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_screen.dart';
import 'package:delegate_app/features/notifications/presentation/pages/notifications_page.dart';
import 'package:delegate_app/features/feedback/presentation/pages/submit_feedback_screen.dart';
import 'package:delegate_app/features/feedback/presentation/pages/my_feedbacks_screen.dart';
import 'package:delegate_app/features/feedback/presentation/pages/admin_feedbacks_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/company_search_screen.dart';
import 'package:delegate_app/features/feedback/presentation/bloc/feedback_bloc.dart';
import 'package:delegate_app/features/feedback/presentation/bloc/admin_feedback_bloc.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:delegate_app/core/services/analytics_trackers.dart';

// Photo Permission Feature Imports
import 'package:delegate_app/features/photo_permission/presentation/pages/supervisor_permissions_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/supervisor_photos_screen.dart';
import 'package:delegate_app/features/admin/presentation/widgets/company_supervisor_navigation.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/marketing_permissions_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/delegate_camera_capture_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/features/admin/presentation/bloc/branch_bloc.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  // TAS-683: named pageless routes only; router pages are reported by
  // attachAnalyticsRouteTracking (main.dart). No-op outside store builds.
  observers: [AnalyticsNavigatorObserver()],
  // Forced update (TAS-66): while the gate blocks, every location (deep links,
  // notification taps, the logout redirect in main.dart) lands on the update
  // page. Re-evaluated whenever the gate decision changes.
  refreshListenable: AppVersionGate.decision,
  redirect: (context, state) {
    if (!AppVersionGate.isBlocked) return null;
    if (state.matchedLocation == AppVersionGate.routePath) return null;
    return AppVersionGate.routePath;
  },
  // TAS-359: an unknown location (old deep link, wrong path) shows an Arabic
  // page with «back to home» instead of GoRouter's English default. The
  // forced-update redirect above still runs first.
  errorBuilder: (context, state) => const RouteNotFoundScreen(),
  routes: [
    GoRoute(
      path: '/',
      pageBuilder: (context, state) =>
          AppMotionPage.fade(state: state, child: const SplashScreen()),
    ),
    GoRoute(
      path: AppVersionGate.routePath,
      pageBuilder: (context, state) =>
          AppMotionPage.fade(state: state, child: const UpdateRequiredScreen()),
    ),
    GoRoute(
      path: '/login',
      // Splash → login: M3 fade-through (90ms out + 210ms in). The header
      // colour equals the splash colour, so only the sheet content fades in.
      pageBuilder: (context, state) {
        AdminDesktopShellRouting.clearPendingPage();
        return AppMotionPage.fadeThrough(
          state: state,
          child: const LoginScreen(),
        );
      },
    ),
    // TAS-1099: the old HR-only login screen is gone; old links and
    // bookmarks land on the one M3 login screen. The forced-update redirect
    // above still runs first.
    GoRoute(path: '/hr/login', redirect: (context, state) => '/login'),
    // TAS-1207: the link of a supervisor invite (App Link / Universal Link).
    GoRoute(
      path: InviteLinks.path,
      pageBuilder: (context, state) {
        final inviteId = state.uri.queryParameters['inviteId'] ?? '';
        return AppMotionPage.fade(
          state: state,
          child: InviteSignupScreen(
            key: ValueKey(inviteId),
            inviteId: inviteId,
          ),
        );
      },
    ),
    GoRoute(
      path: '/home',
      pageBuilder: (context, state) {
        final delegate = state.extra is Delegate
            ? state.extra as Delegate
            : null;
        if (delegate == null) {
          return AppMotionPage.fadeThrough(
            state: state,
            child: const SplashScreen(),
          );
        }
        if (WebHrSystemRedirect.appliesTo(delegate)) {
          return AppMotionPage.fadeThrough(
            state: state,
            child: WebHrSystemRedirect(delegate: delegate),
          );
        }
        return AppMotionPage.fadeThrough(
          state: state,
          child: delegateHomeShell(
            key: ValueKey(
              '${delegate.uid}_${delegate.organizationUID}_${delegate.companyUID}',
            ),
            delegate: delegate,
          ),
        );
      },
    ),
    GoRoute(
      path: '/admin/home',
      pageBuilder: (context, state) {
        final delegate = state.extra is Delegate
            ? state.extra as Delegate
            : null;
        // Web desktop shell page (`?p=`); kept across the splash after a reload.
        final page = state.uri.queryParameters['p'];
        if (delegate == null) {
          if (WebRuntimePolicy.isWeb) {
            AdminDesktopShellRouting.takeInitialPage(
              signedIn: false,
              useShell: false,
              queryPage: page,
            );
          }
          return AppMotionPage.fadeThrough(
            state: state,
            child: const SplashScreen(),
          );
        }
        if (WebHrSystemRedirect.appliesTo(delegate)) {
          AdminDesktopShellRouting.clearPendingPage();
          return AppMotionPage.fadeThrough(
            state: state,
            child: WebHrSystemRedirect(delegate: delegate),
          );
        }
        return AppMotionPage.fadeThrough(
          state: state,
          // Web-only desktop shell (>= 840dp); mobile/narrow keep AdminMainScreen.
          child: Builder(
            builder: (context) {
              final useShell = AdminDesktopShellRouting.shouldUse(
                context,
                delegate,
              );
              final initial = AdminDesktopShellRouting.takeInitialPage(
                signedIn: true,
                useShell: useShell,
                queryPage: page,
              );
              return adminHomeShell(
                delegate: delegate,
                useShell: useShell,
                initialPage: initial,
              );
            },
          ),
        );
      },
    ),
    GoRoute(
      path: '/marketing/home',
      pageBuilder: (context, state) {
        final delegate = state.extra is Delegate
            ? state.extra as Delegate
            : null;
        if (delegate == null) {
          return AppMotionPage.fadeThrough(
            state: state,
            child: const SplashScreen(),
          );
        }
        return AppMotionPage.fadeThrough(
          state: state,
          child: marketingHomeShell(delegate: delegate),
        );
      },
    ),
    GoRoute(
      path: '/accountant/home',
      pageBuilder: (context, state) {
        final delegate = state.extra is Delegate
            ? state.extra as Delegate
            : null;
        if (delegate == null) {
          return AppMotionPage.fadeThrough(
            state: state,
            child: const SplashScreen(),
          );
        }
        return AppMotionPage.fadeThrough(
          state: state,
          child: accountantHomeShell(delegate: delegate),
        );
      },
    ),
    // HR shell: `/hr/home` and one URL per sidebar page (TAS-139). All of
    // them share one page key, so a URL change updates the mounted shell
    // (its tab follows the URL) instead of building a new one.
    // TAS-190: `/hr/<slug>/delegate/<id>` is the delegate attendance detail
    // page over that tab, on the same shell page.
    for (final path in [
      ...hrShellRoutePaths(),
      ...hrShellDelegateDetailRoutePaths(),
    ])
      GoRoute(
        path: path,
        redirect: hrShellRedirect,
        pageBuilder: (context, state) => AppMotionPage.fadeThrough(
          state: state,
          key: kHrShellPageKey,
          child: hrShellRouteChild(context, state),
        ),
      ),
    GoRoute(
      path: '/admin/branch-details',
      pageBuilder: (context, state) {
        final branch = state.extra as BranchModel;
        return AppMotionPage.sharedAxis(
          state: state,
          child: BranchDetailsScreen(branch: branch),
        );
      },
    ),
    GoRoute(
      path: '/task-details',
      pageBuilder: (context, state) {
        final extras = state.extra as Map<String, dynamic>;
        return AppMotionPage.sharedAxis(
          state: state,
          child: TaskDetailsScreen(
            task: extras['task'] as TaskEntity,
            isAdmin: extras['isAdmin'] as bool,
            organizationId: extras['organizationId'] as String,
            currentUserId: extras['currentUserId'] as String?,
            currentUserRole: extras['currentUserRole'] as String?,
            currentUserCompanyId: extras['currentUserCompanyId'] as String?,
            currentUserName: extras['currentUserName'] as String?,
          ),
        );
      },
    ),
    GoRoute(
      path: '/tasks/:taskId',
      pageBuilder: (context, state) {
        final taskId = state.pathParameters['taskId'] ?? '';
        final extra = state.extra;
        final delegate = extra is Delegate ? extra : null;
        return AppMotionPage.sharedAxis(
          state: state,
          child: TaskDetailsLoaderScreen(
            taskId: taskId,
            delegate: delegate,
            // TAS-532: the chain the task lives in (push / notification).
            org: taskOrgParam(state.uri.queryParameters['org']),
          ),
        );
      },
    ),
    GoRoute(
      path: '/privacy-policy',
      pageBuilder: (context, state) => AppMotionPage.sharedAxis(
        state: state,
        child: const PrivacyPolicyScreen(),
      ),
    ),
    GoRoute(
      path: '/notifications',
      pageBuilder: (context, state) {
        final delegate = state.extra as Delegate;
        return AppMotionPage.sharedAxis(
          state: state,
          child: NotificationsPage(delegate: delegate),
        );
      },
    ),
    GoRoute(
      path: '/submit-feedback',
      pageBuilder: (context, state) {
        final delegate = state.extra as Delegate;
        return AppMotionPage.sharedAxis(
          state: state,
          child: BlocProvider(
            create: (_) => di.sl<FeedbackBloc>(),
            child: SubmitFeedbackScreen(delegate: delegate),
          ),
        );
      },
    ),
    GoRoute(
      path: '/my-feedbacks',
      pageBuilder: (context, state) {
        final delegate = state.extra as Delegate;
        return AppMotionPage.sharedAxis(
          state: state,
          child: BlocProvider(
            create: (_) => di.sl<FeedbackBloc>(),
            child: MyFeedbacksScreen(delegate: delegate),
          ),
        );
      },
    ),
    GoRoute(
      path: '/admin/feedbacks',
      pageBuilder: (context, state) {
        return AppMotionPage.sharedAxis(
          state: state,
          child: BlocProvider(
            create: (_) => di.sl<AdminFeedbackBloc>(),
            // TAS-1000: a typed address opens it only for its role.
            child: RoleGuardedRoute(
              allowed: adminFeedbacksRouteRoles,
              child: (_) => const AdminFeedbacksScreen(),
            ),
          ),
        );
      },
    ),
    GoRoute(
      path: '/admin/company-search',
      pageBuilder: (context, state) {
        final organizationUID = state.extra as String?;
        return AppMotionPage.sharedAxis(
          state: state,
          // TAS-1000: a typed address opens it only for its roles.
          child: RoleGuardedRoute(
            allowed: companySearchRouteRoles,
            child: (_) => CompanySearchScreen(organizationUID: organizationUID),
          ),
        );
      },
    ),
    // TAS-1000: no `/marketing/search` route. Every entry opens the search
    // with Navigator.push, so the route only served a typed address, which
    // reached delegate search and the profile delete for any role. An old
    // link now shows RouteNotFoundScreen (TAS-359).
    GoRoute(
      path: '/help-videos',
      // TAS-1106: opened from the menu or a push, always with its viewer.
      redirect: (context, state) => state.extra is Delegate ? null : '/',
      pageBuilder: (context, state) => AppMotionPage.sharedAxis(
        state: state,
        child: HelpVideosPage(
          viewer: state.extra as Delegate,
          cubit: di.sl<HelpVideosCubit>(),
          initialVideoId: state.uri.queryParameters['video'],
        ),
      ),
    ),
    GoRoute(
      path: '/user-profile',
      pageBuilder: (context, state) {
        final delegate = state.extra is Delegate
            ? state.extra as Delegate
            : null;
        return AppMotionPage.sharedAxis(
          state: state,
          child: UserProfileScreen(delegate: delegate),
        );
      },
    ),
    GoRoute(
      path: '/profile',
      pageBuilder: (context, state) {
        final delegate = state.extra as Delegate;
        return AppMotionPage.sharedAxis(
          state: state,
          child: BlocProvider(
            create: (_) => di.sl<ProfileBloc>(),
            child: ProfileScreen(delegate: delegate, showBackButton: true),
          ),
        );
      },
    ),
    GoRoute(
      path: '/admin/company-details',
      pageBuilder: (context, state) {
        final company = state.extra as Company;
        return AppMotionPage.sharedAxis(
          state: state,
          child: CompanyDetailsScreen(company: company),
        );
      },
    ),
    GoRoute(
      path: '/photo-permissions/supervisor',
      pageBuilder: (context, state) {
        final delegate = state.extra as Delegate;
        // TAS-1130: the company supervisor's permissions are a tab.
        if (usesSupervisorDrawer(delegate)) {
          return AppMotionPage.sharedAxis(
            state: state,
            child: SupervisorPhotosScreen(
              delegate: delegate,
              initialTab: SupervisorPhotosScreen.permissionsTab,
              focusPermissionId: state.uri.queryParameters['permissionId'],
            ),
          );
        }
        return AppMotionPage.sharedAxis(
          state: state,
          child: MultiBlocProvider(
            providers: [
              BlocProvider(create: (_) => di.sl<PhotoPermissionBloc>()),
              BlocProvider(create: (_) => di.sl<BranchBloc>()),
            ],
            child: SupervisorPermissionsScreen(
              supervisorDelegate: delegate,
              // TAS-584: opened from a push on one request.
              focusPermissionId: state.uri.queryParameters['permissionId'],
            ),
          ),
        );
      },
    ),
    GoRoute(
      path: '/photo-permissions/marketing',
      pageBuilder: (context, state) {
        final delegate = state.extra as Delegate;
        return AppMotionPage.sharedAxis(
          state: state,
          child: BlocProvider(
            create: (_) => di.sl<PhotoPermissionBloc>(),
            child: MarketingPermissionsScreen(
              marketingDelegate: delegate,
              // TAS-584: opened from a push on one request.
              focusPermissionId: state.uri.queryParameters['permissionId'],
            ),
          ),
        );
      },
    ),
    GoRoute(
      path: '/photo-permissions/delegate',
      pageBuilder: (context, state) {
        // TAS-584: a push on an approved permission passes the permission
        // too, so the capture screen opens on it.
        final extra = state.extra;
        final args = extra is DelegateCameraArgs
            ? extra
            : DelegateCameraArgs(extra as Delegate);
        return AppMotionPage.sharedAxis(
          state: state,
          child: BlocProvider(
            create: (_) => di.sl<PhotoPermissionBloc>(),
            child: DelegateCameraCaptureScreen(
              delegate: args.delegate,
              initialPermission: args.initialPermission,
            ),
          ),
        );
      },
    ),
    // Unknown HR shell URLs fall back to the overview (TAS-139). Kept last
    // so every known `/hr/...` route matches first.
    GoRoute(path: '/hr/:slug', redirect: (_, _) => kWebHrSystemPath),
    GoRoute(path: '/hr/:slug/:rest', redirect: (_, _) => kWebHrSystemPath),
  ],
);
