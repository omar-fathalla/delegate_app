import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/admin/domain/usecases/get_company_delegates.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_event.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_state.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class AdminDelegatesBloc
    extends Bloc<AdminDelegatesEvent, AdminDelegatesState> {
  final GetCompanyDelegates getCompanyDelegates;
  static final Map<String, List<Delegate>> _delegatesCache = {};
  static final Map<String, DateTime> _delegatesCacheTime = {};

  static void clearCache() {
    _delegatesCache.clear();
    _delegatesCacheTime.clear();
  }

  AdminDelegatesBloc({required this.getCompanyDelegates})
    : super(AdminDelegatesInitial()) {
    // TAS-894: a newer load cancels the one still running, so the last
    // request wins (pull to refresh + a card refresh one after the other).
    on<LoadCompanyDelegates>(
      _onLoadCompanyDelegates,
      transformer: restartable(),
    );
  }

  Future<void> _onLoadCompanyDelegates(
    LoadCompanyDelegates event,
    Emitter<AdminDelegatesState> emit,
  ) async {
    final cacheKey =
        '${event.organizationUID}_${event.companyUID}'
        '_${event.preferOrganizationUID}';
    final cached = _delegatesCache[cacheKey];
    final current = state;
    // TAS-894: the list kept on screen during a reload, if any.
    AdminDelegatesLoaded? kept;

    // If cached data is available, emit loaded state immediately for 0ms loading
    if (cached != null) {
      emit(AdminDelegatesLoaded(delegates: cached));
    } else if (event.keepListOnReload && current is AdminDelegatesLoaded) {
      kept = current;
      // TAS-894: a refresh (cache cleared after an edit / suspend) keeps the
      // list on screen and reloads behind it instead of a whole-screen
      // skeleton.
      emit(
        AdminDelegatesLoaded(
          delegates: current.delegates,
          warning: current.warning,
          refreshing: true,
        ),
      );
    } else {
      emit(AdminDelegatesLoading());
    }

    final result = await getCompanyDelegates(
      GetCompanyDelegatesParams(
        organizationUID: event.organizationUID,
        companyUID: event.companyUID,
        preferOrganizationUID: event.preferOrganizationUID,
      ),
    );

    // TAS-894: a newer load cancelled this one (restartable). Its result is
    // older, so it must not land in the shared cache either.
    if (emit.isDone) return;

    final keptList = kept;
    result.fold(
      (failure) {
        if (cached != null) return; // the cached list stays (as before)
        if (keptList != null) {
          // TAS-894: a failed refresh keeps the list and says why (banner
          // with retry).
          emit(
            AdminDelegatesLoaded(
              delegates: keptList.delegates,
              warning: failure.message,
            ),
          );
        } else {
          emit(AdminDelegatesError(message: failure.message));
        }
      },
      (page) {
        _delegatesCache[cacheKey] = page.delegates;
        _delegatesCacheTime[cacheKey] = DateTime.now();
        emit(
          AdminDelegatesLoaded(
            delegates: page.delegates,
            warning: page.warning,
          ),
        );
      },
    );
  }
}
