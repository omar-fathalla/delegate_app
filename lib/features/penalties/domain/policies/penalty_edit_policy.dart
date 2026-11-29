import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';

/// TAS-474 (user decision 2026-11-29): a disputed penalty keeps its amount
/// and delegate until the dispute decision (respondToPenalty), and the rules
/// deny the edit screen's save. The edit screen is not opened for it.
bool canEditPenalty(PenaltyStatus status) => status != PenaltyStatus.disputed;

/// Shown instead of the edit screen for a disputed penalty.
const String kDisputedPenaltyEditBlockedMessage =
    'الجزاء عليه اعتراض مستني قرار، ومايتعدّلش لحد القرار.';
