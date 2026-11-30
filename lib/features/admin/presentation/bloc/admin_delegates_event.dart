import 'package:equatable/equatable.dart';

abstract class AdminDelegatesEvent extends Equatable {
  const AdminDelegatesEvent();

  @override
  List<Object> get props => [];
}

class LoadCompanyDelegates extends AdminDelegatesEvent {
  final String organizationUID;
  final String companyUID;

  /// TAS-642: the caller's chain, so the copy in it wins when a delegate is
  /// in several chains. Empty (HR, tasks) keeps the old rule.
  final String preferOrganizationUID;

  const LoadCompanyDelegates({
    required this.organizationUID,
    required this.companyUID,
    this.preferOrganizationUID = '',
  });

  @override
  List<Object> get props =>
      [organizationUID, companyUID, preferOrganizationUID];
}
