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

  /// TAS-894: a reload from a loaded list keeps the list on screen
  /// (`refreshing`) instead of Loading, and a failed reload keeps it with
  /// the reason as `warning`. Only for screens that draw both (the
  /// delegates screen); the HR tab keeps Loading / Error.
  final bool keepListOnReload;

  const LoadCompanyDelegates({
    required this.organizationUID,
    required this.companyUID,
    this.preferOrganizationUID = '',
    this.keepListOnReload = false,
  });

  @override
  List<Object> get props => [
    organizationUID,
    companyUID,
    preferOrganizationUID,
    keepListOnReload,
  ];
}
