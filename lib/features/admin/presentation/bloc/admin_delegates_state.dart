import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:equatable/equatable.dart';

abstract class AdminDelegatesState extends Equatable {
  const AdminDelegatesState();

  @override
  List<Object?> get props => [];
}

class AdminDelegatesInitial extends AdminDelegatesState {}

class AdminDelegatesLoading extends AdminDelegatesState {}

class AdminDelegatesLoaded extends AdminDelegatesState {
  final List<Delegate> delegates;
  final String? warning;

  /// TAS-894: a reload is running behind the list. The list stays on screen
  /// (no skeleton) so the screen keeps its Scaffold, search and filters.
  final bool refreshing;

  const AdminDelegatesLoaded({
    required this.delegates,
    this.warning,
    this.refreshing = false,
  });

  @override
  List<Object?> get props => [delegates, warning, refreshing];
}

class AdminDelegatesError extends AdminDelegatesState {
  final String message;

  const AdminDelegatesError({required this.message});

  @override
  List<Object?> get props => [message];
}
