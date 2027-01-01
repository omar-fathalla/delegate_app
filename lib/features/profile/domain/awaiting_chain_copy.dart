import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

/// TAS-1193: a chain copy that its chain's admin did not approve yet: a papers
/// request of the base chain (`pending`, reason `create`). Since a delegate
/// who already works in the company can be sent with the same uid, such a copy
/// can sit next to working ones.
bool isAwaitingChainCopy(Delegate d) =>
    d.status == DelegateStatus.pending && d.statusReason == 'create';

/// Which of two copies of one person a list shows, as far as the first
/// approval says: true = [candidate], false = [current], null = no opinion.
/// A waiting copy never hides one that says how the delegate really is.
bool? settledCopyWins({
  required Delegate current,
  required Delegate candidate,
}) {
  final waiting = isAwaitingChainCopy(current);
  return waiting == isAwaitingChainCopy(candidate) ? null : waiting;
}
