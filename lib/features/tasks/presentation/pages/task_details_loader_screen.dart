import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/core/services/firestore_resilience_helper.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/auth/presentation/go_role_home.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/data/models/task_model.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_screen.dart';
import 'package:delegate_app/features/tasks/presentation/task_details_access.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Loads a task by id (used by `/tasks/:taskId` from a notification).
class TaskDetailsLoaderScreen extends StatefulWidget {
  const TaskDetailsLoaderScreen({
    super.key,
    required this.taskId,
    this.delegate,
    this.firestore,
    this.fetchTask,
  });

  final String taskId;
  final Delegate? delegate;
  final FirebaseFirestore? firestore;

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
  late final Delegate? _delegate;

  @override
  void initState() {
    super.initState();
    _delegate = widget.delegate;
    _load();
  }

  FirebaseFirestore get _db => widget.firestore ?? FirebaseFirestore.instance;

  Future<void> _load() async {
    final delegate = _delegate ?? _delegateFromAuth();
    final org = delegate?.organizationUID.trim() ?? '';
    final id = widget.taskId.trim();
    if (id.isEmpty) {
      setState(() {
        _missing = true;
        _error = null;
        _task = null;
      });
      return;
    }
    if (org.isEmpty) {
      // TAS-359: no session yet (e.g. a cold start from a push before the
      // auth state is restored). That is a retryable error, not «the task
      // does not exist».
      setState(() {
        _missing = false;
        _error = StateError('no signed-in delegate');
        _task = null;
      });
      return;
    }
    setState(() {
      _error = null;
      _missing = false;
    });
    try {
      final ref = _db
          .collection('organizations')
          .doc(org)
          .collection('tasks')
          .doc(id);
      final fetch = widget.fetchTask;
      final snap = fetch != null ? await fetch(ref) : await ref.getResilient();
      if (!mounted) return;
      if (!snap.exists) {
        setState(() {
          _missing = true;
          _task = null;
        });
        return;
      }
      setState(() {
        _task = TaskModel.fromFirestore(snap);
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
          _missing = true;
          _error = null;
          _task = null;
        });
        return;
      }
      setState(() => _error = e);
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
    final delegate = _delegate ?? _delegateFromAuth();
    final task = _task;
    // TAS-527: opened from a push (`appRouter.go`) the stack holds only this
    // page, so there is no back arrow and Android back closes the app. Offer
    // «back to home» and send system back home instead, for the loaded task
    // too. TAS-564: the role home, not `/`, so a session without «remember
    // me» stays signed in.
    final isRoot =
        !(GoRouter.maybeOf(context)?.canPop() ??
            Navigator.of(context).canPop());
    if (task != null && delegate != null) {
      final details = TaskDetailsScreen(
        task: task,
        isAdmin: taskNotificationOpensAsAdmin(delegate.role),
        organizationId: delegate.organizationUID,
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
          child: _missing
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
