import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/core/services/firestore_resilience_helper.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/auth/domain/delegate_chain_merge.dart';
import 'package:delegate_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/auth/presentation/go_role_home.dart';
import 'package:delegate_app/features/home/presentation/switch_delegate_chain.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/data/models/task_model.dart';
import 'package:delegate_app/features/tasks/domain/task_chains.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_screen.dart';
import 'package:delegate_app/features/tasks/presentation/task_details_access.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

/// TAS-532: the copy of this phone that owns a task of chain [org]: a field
/// delegate copy in [org] whose uid is [assignedTo]. A task sent to all the
/// company's delegates (`all` / `الكل`) takes the copy in its [companyId].
/// Null when no copy fits (other sectors, another person's task).
Delegate? taskOwnerCopy(
  Iterable<Delegate> copies, {
  required String org,
  required String assignedTo,
  required String companyId,
}) {
  final assigned = assignedTo.trim();
  final company = companyId.trim();
  final inOrg = copies.where(
    (d) => d.role == UserRole.delegate && d.organizationUID == org,
  );
  if (assigned == 'all' || assigned == 'الكل') {
    for (final d in inOrg) {
      if (company.isEmpty || d.companyUID == company) return d;
    }
    return null;
  }
  if (assigned.isEmpty) return null;
  for (final d in inOrg) {
    if (d.uid == assigned) return d;
  }
  return null;
}

/// TAS-532: a staff copy of the same [role] in chain [org] (a sender or a
/// supervisor opening a task alert of another chain), in the task's
/// [companyId] when both have one. Null for a field delegate.
Delegate? taskStaffCopy(
  Iterable<Delegate> copies, {
  required String org,
  required UserRole role,
  required String companyId,
}) {
  if (role == UserRole.delegate) return null;
  final company = companyId.trim();
  for (final d in copies) {
    if (d.role != role || d.organizationUID != org) continue;
    if (company.isEmpty || d.companyUID.isEmpty || d.companyUID == company) {
      return d;
    }
  }
  return null;
}

/// TAS-1028: waits before reading the task again after a network error.
/// A push tapped right after the app comes back from the background often
/// meets a network that is still waking up (seen: `unavailable`, «Unable to
/// resolve host firestore.googleapis.com»), so the first read fails while a
/// retry a moment later works. The page keeps its spinner during these waits
/// and shows «retry» only when they are all used.
const taskLoadRetryDelays = [
  Duration(seconds: 1),
  Duration(seconds: 2),
  Duration(seconds: 4),
];

/// TAS-532: roles that see every chain (rules: global staff), so a task of
/// another chain opens as it is, without a switch.
bool _seesEveryChain(UserRole role) =>
    role == UserRole.superAdmin || role == UserRole.technicalSupport;

/// Loads a task by id (used by `/tasks/:taskId` from a notification).
///
/// TAS-532: [org] is the chain the task lives in (`?org=` from the push or
/// the notification). When it is another chain than the copy in use, the
/// task is read from [org], and the person is offered a switch to their
/// copy there before it opens.
class TaskDetailsLoaderScreen extends StatefulWidget {
  const TaskDetailsLoaderScreen({
    super.key,
    required this.taskId,
    this.delegate,
    this.org,
    this.firestore,
    this.fetchTask,
    this.authRepository,
    this.persistDelegate,
  });

  final String taskId;
  final Delegate? delegate;
  final String? org;
  final FirebaseFirestore? firestore;

  /// Cached and refreshed copies of the phone (default: the app's).
  final AuthRepository? authRepository;

  /// Test seam for [switchDelegateChain]'s save of the new copy.
  @visibleForTesting
  final Future<void> Function(Delegate copy)? persistDelegate;

  /// Test seam: replaces the read so a test can throw the errors the real
  /// rules return (fake Firestore has no rules).
  @visibleForTesting
  final Future<DocumentSnapshot<Map<String, dynamic>>> Function(
    DocumentReference<Map<String, dynamic>> ref,
  )?
  fetchTask;

  @override
  State<TaskDetailsLoaderScreen> createState() =>
      _TaskDetailsLoaderScreenState();
}

class _TaskDetailsLoaderScreenState extends State<TaskDetailsLoaderScreen> {
  Object? _error;
  bool _missing = false;
  TaskModel? _task;

  /// TAS-532: the task is in another chain the account cannot open.
  bool _chainUnavailable = false;

  /// TAS-532: the person's copy in the task's chain; set with [_task] when
  /// the task is in another chain, so the page offers a switch first.
  Delegate? _switchTo;
  bool _switching = false;

  /// TAS-532: the chain the shown task was read from, when it is not the
  /// copy's own (global roles, and company staff on their company's task).
  String? _readOrg;

  /// How long the one refresh of the phone's copies may take.
  static const _refreshTimeout = Duration(seconds: 10);

  @override
  void initState() {
    super.initState();
    _load();
  }

  FirebaseFirestore get _db => widget.firestore ?? FirebaseFirestore.instance;

  AuthRepository get _repo => widget.authRepository ?? di.sl<AuthRepository>();

  /// TAS-532: the copy in use: the route `extra`, else [CurrentSession] (a
  /// chain switch updates it, not the [AuthBloc]), else the [AuthBloc] one.
  /// The read and the page both use this, so they never mix two copies.
  Delegate? _resolveDelegate() =>
      widget.delegate ?? CurrentSession.delegate ?? _delegateFromAuth();

  Future<void> _load() async {
    final delegate = _resolveDelegate();
    final current = delegate?.organizationUID.trim() ?? '';
    final id = widget.taskId.trim();
    if (id.isEmpty) {
      setState(() {
        _missing = true;
        _error = null;
        _task = null;
      });
      return;
    }
    if (delegate == null || current.isEmpty) {
      // TAS-359: no session yet (e.g. a cold start from a push before the
      // auth state is restored). That is a retryable error, not «the task
      // does not exist». TAS-532: decided on the delegate, never on `?org=`.
      setState(() {
        _missing = false;
        _error = StateError('no signed-in delegate');
        _task = null;
      });
      return;
    }
    final requested = widget.org?.trim() ?? '';
    final org = requested.isEmpty ? current : requested;
    final otherChain = org != current;
    setState(() {
      _error = null;
      _missing = false;
      _chainUnavailable = false;
      _switchTo = null;
      _readOrg = null;
    });
    try {
      final ref = _db
          .collection('organizations')
          .doc(org)
          .collection('tasks')
          .doc(id);
      final snap = await _readTask(ref);
      if (!mounted) return;
      if (!snap.exists) {
        setState(() {
          _missing = true;
          _task = null;
        });
        return;
      }
      final task = TaskModel.fromFirestore(snap);
      // TAS-1194: company staff work with their company's tasks in any chain.
      final ownCompanyTask =
          task.companyId == delegate.companyUID &&
          tasksAcrossChains(
            roleName: delegate.role.name,
            companyId: delegate.companyUID,
          );
      if (otherChain && (_seesEveryChain(delegate.role) || ownCompanyTask)) {
        setState(() {
          _readOrg = org;
          _task = task;
        });
        return;
      }
      if (otherChain) {
        final copy = await _ownerCopy(delegate, org, task);
        if (!mounted) return;
        if (copy == null) {
          setState(() {
            _chainUnavailable = true;
            _task = null;
          });
          return;
        }
        setState(() {
          _switchTo = copy;
          _task = task;
        });
        return;
      }
      setState(() {
        _task = task;
        _missing = false;
      });
    } catch (e) {
      if (!mounted) return;
      // TAS-527: the task read rule reads `resource.data`, so a deleted task
      // comes back as permission-denied, not as a missing snapshot. Only with
      // a Firebase user is that «gone»; without one (lost session, cold start
      // from a push) it is a retryable error, like `unauthenticated`.
      if (taskLoadErrorMeansMissing(e)) {
        setState(() {
          // TAS-532: refused in another chain = not open to this account.
          _missing = !otherChain;
          _chainUnavailable = otherChain;
          _error = null;
          _task = null;
        });
        return;
      }
      setState(() => _error = e);
    }
  }

  /// TAS-1028: reads [ref], again after each of [taskLoadRetryDelays] while
  /// the error is a network one ([taskLoadErrorIsTransient]). Any other error
  /// (a refusal, a bad document) is thrown at once.
  Future<DocumentSnapshot<Map<String, dynamic>>> _readTask(
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    final fetch = widget.fetchTask;
    for (var attempt = 0; ; attempt++) {
      try {
        return fetch != null ? await fetch(ref) : await ref.getResilient();
      } catch (e) {
        final retry =
            mounted &&
            attempt < taskLoadRetryDelays.length &&
            taskLoadErrorIsTransient(e);
        debugPrint(
          'TaskDetailsLoader: read ${ref.path} failed '
          '(attempt ${attempt + 1}${retry ? ', will retry' : ''}): $e',
        );
        if (!retry) rethrow;
        await Future<void>.delayed(taskLoadRetryDelays[attempt]);
        if (!mounted) rethrow;
      }
    }
  }

  /// TAS-532: the phone's copy that owns [task] in [org]: from the saved
  /// copies first, then from one refresh (the saved list can be old,
  /// TAS-271 / TAS-272), searching the list the refresh returned.
  Future<Delegate?> _ownerCopy(
    Delegate current,
    String org,
    TaskModel task,
  ) async {
    Delegate? pick(Iterable<Delegate> copies) =>
        taskOwnerCopy(
          copies,
          org: org,
          assignedTo: task.assignedTo,
          companyId: task.companyId,
        ) ??
        taskStaffCopy(
          copies,
          org: org,
          role: current.role,
          companyId: task.companyId,
        );

    final repo = _repo;
    var cached = const <Delegate>[];
    var cacheRead = false;
    (await repo.getCachedAllDelegates()).fold((_) {}, (l) {
      cached = l;
      cacheRead = true;
    });
    final found = pick(cached);
    if (found != null) return found;
    final phone = current.phoneNumber.trim();
    if (phone.isEmpty) return null;
    final DelegateProfilesRefresh? read;
    try {
      read =
          (await repo.refreshDelegateProfiles(phone).timeout(_refreshTimeout))
              .fold((_) => null, (r) => r);
    } on TimeoutException {
      return null;
    }
    if (read == null) return null;
    // The same list MainScreen keeps (TAS-681): a new copy counts only when
    // sign-in allowed its id, so the switch never lands on a copy the rules
    // refuse. Searched here, since the refresh itself saves nothing.
    final merged = mergeDelegateChains(
      cached: cached,
      fresh: read.delegates,
      fromServer: read.fromServer,
      allowedIds: read.allowedIds,
    );
    // Like MainScreen, only a field delegate rewrites the saved list: other
    // roles keep copies of other roles there that this read does not return.
    // Never when the saved list could not be read: the merge would then keep
    // only this read, which may be one chain (TAS-681).
    if (current.role == UserRole.delegate && cacheRead && merged.isNotEmpty) {
      await repo.cacheAllDelegates(merged);
    }
    return pick(merged);
  }

  Future<void> _switchAndOpen(Delegate copy) async {
    if (_switching) return;
    setState(() => _switching = true);
    try {
      await switchDelegateChain(
        context,
        copy,
        openTaskId: widget.taskId.trim(),
        persist: widget.persistDelegate,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _switchTo = null;
          _task = null;
        });
      }
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Delegate? _delegateFromAuth() {
    final state = context.read<AuthBloc>().state;
    if (state is AuthAuthenticated) return state.delegate;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final delegate = _resolveDelegate();
    final task = _task;
    final switchTo = _switchTo;
    // TAS-527: opened from a push (`appRouter.go`) the stack holds only this
    // page, so there is no back arrow and Android back closes the app. Offer
    // «back to home» and send system back home instead, for the loaded task
    // too. TAS-564: the role home, not `/`, so a session without «remember
    // me» stays signed in.
    final isRoot =
        !(GoRouter.maybeOf(context)?.canPop() ??
            Navigator.of(context).canPop());
    if (task != null && delegate != null && switchTo == null) {
      final details = TaskDetailsScreen(
        task: task,
        isAdmin: taskNotificationOpensAsAdmin(delegate.role),
        organizationId: _readOrg ?? delegate.organizationUID,
        currentUserId: delegate.uid,
        currentUserRole: delegate.role.name,
        currentUserCompanyId: delegate.companyUID,
        currentUserName: delegate.fullName,
        leading: isRoot
            ? IconButton(
                key: const Key('task_details_home'),
                tooltip: l10n.backToHome,
                onPressed: () => goRoleHome(context),
                icon: const Icon(Symbols.home_rounded),
              )
            : null,
      );
      return isRoot ? _backGoesHome(details) : details;
    }
    final sessionLost = _error is FirebaseException && !firestoreHasAuthUser();
    final homeButton = isRoot
        ? Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextButton.icon(
              key: const Key('task_loader_home'),
              onPressed: () => goRoleHome(context),
              icon: const Icon(Symbols.home_rounded),
              label: Text(l10n.backToHome),
            ),
          )
        : null;
    final scaffold = Scaffold(
      appBar: AppBar(title: Text(l10n.tasks)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          // TAS-359: a deleted / unknown task says so, with no retry (it
          // would never succeed); a failed load keeps «retry».
          child: switchTo != null
              ? Column(
                  key: const Key('task_loader_switch_chain'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Symbols.swap_horiz_rounded, size: 48),
                    const SizedBox(height: TashilSpacing.md),
                    Text(
                      l10n.taskInOtherChain(delegateChainLabel(switchTo)),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: TashilSpacing.lg),
                    FilledButton(
                      key: const Key('task_loader_switch_button'),
                      onPressed: _switching
                          ? null
                          : () => _switchAndOpen(switchTo),
                      child: Text(l10n.taskSwitchChainAndOpen),
                    ),
                    ?homeButton,
                  ],
                )
              : _chainUnavailable
              ? Column(
                  key: const Key('task_loader_chain_unavailable'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Symbols.task_alt_rounded, size: 48),
                    const SizedBox(height: TashilSpacing.md),
                    Text(
                      l10n.taskChainUnavailable,
                      textAlign: TextAlign.center,
                    ),
                    ?homeButton,
                  ],
                )
              : _missing
              ? Column(
                  key: const Key('task_loader_missing'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Symbols.task_alt_rounded, size: 48),
                    const SizedBox(height: 12),
                    Text(l10n.taskNotFound, textAlign: TextAlign.center),
                    ?homeButton,
                  ],
                )
              : _error != null || delegate == null
              ? Column(
                  key: const Key('task_loader_error'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Symbols.task_alt_rounded, size: 48),
                    const SizedBox(height: 12),
                    Text(
                      sessionLost
                          ? sessionLostPermissionMessage(firestoreSessionRole())
                          : l10n.somethingWentWrong,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _load, child: Text(l10n.retry)),
                    ?homeButton,
                  ],
                )
              : const CircularProgressIndicator(),
        ),
      ),
    );
    if (!isRoot) return scaffold;
    return _backGoesHome(scaffold);
  }

  /// System back on a push-opened page (nothing under it) goes to the role
  /// home instead of closing the app (TAS-527).
  Widget _backGoesHome(Widget child) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) goRoleHome(context);
    },
    child: child,
  );
}

/// TAS-527: whether a failed task read means the task is gone (deleted, or
/// no longer visible to this person) rather than a retryable failure.
@visibleForTesting
bool taskLoadErrorMeansMissing(Object e) =>
    e is FirebaseException &&
    e.code == 'permission-denied' &&
    firestoreHasAuthUser();

/// TAS-1028: whether a failed task read is a network hiccup worth trying
/// again by itself (offline, DNS not ready, a timed-out call, a token being
/// refreshed), not an answer from the server.
@visibleForTesting
bool taskLoadErrorIsTransient(Object e) {
  if (e is TimeoutException) return true;
  if (e is! FirebaseException) return false;
  return const {
    'unavailable',
    'deadline-exceeded',
    'unauthenticated',
    'aborted',
  }.contains(e.code);
}
