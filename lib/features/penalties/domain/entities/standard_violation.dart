import 'package:delegate_app/features/penalties/data/models/penalty_rule_model.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';

class StandardViolation {
  final int id;
  final String title;
  final double defaultFine;
  final double? repeatedFine;
  final String action1;
  final String? action2;
  final ViolationCategory category;
  final bool isConfidential;
  final String? ruleId;

  const StandardViolation({
    required this.id,
    required this.title,
    required this.defaultFine,
    this.repeatedFine,
    required this.action1,
    this.action2,
    required this.category,
    this.isConfidential = false,
    this.ruleId,
  });

  /// TAS-767: the rules are shared by every company (EGP and AED), so the
  /// amounts here carry no currency word; a screen about one company adds
  /// its currency itself.
  factory StandardViolation.fromRule(PenaltyRuleModel rule, int fallbackId) {
    return StandardViolation(
      // TAS-930: N for `standard_N`; a custom rule's auto id is not a
      // number, so it takes [fallbackId] (the catalog's number).
      id: officialRuleNumber(rule.id) ?? fallbackId,
      title: rule.title,
      defaultFine: rule.defaultFine,
      repeatedFine: rule.repeatedFine,
      action1: rule.defaultFine.toStringAsFixed(0),
      action2: rule.repeatedFine?.toStringAsFixed(0),
      category: rule.category,
      isConfidential: rule.isConfidential,
      ruleId: rule.id,
    );
  }
}

final RegExp _officialRuleId = RegExp(r'^standard_([1-9]\d*)$');

/// The official schedule number N of a `penalty_rules` doc whose id is
/// `standard_N`, or null for a custom rule (auto id) (TAS-930).
int? officialRuleNumber(String ruleId) {
  final m = _officialRuleId.firstMatch(ruleId.trim());
  return m == null ? null : int.tryParse(m.group(1)!);
}

/// One order for every list of `penalty_rules` (TAS-930): official rules
/// by their number N (`standard_2` before `standard_10`), then custom rules
/// by `createdAt`, then title. Firestore returns docs in id order, which is
/// textual ("standard_10" before "standard_2").
int comparePenaltyRules(PenaltyRuleModel a, PenaltyRuleModel b) {
  final na = officialRuleNumber(a.id);
  final nb = officialRuleNumber(b.id);
  if (na != null && nb != null) return na.compareTo(nb);
  if (na != null) return -1;
  if (nb != null) return 1;
  final byDate = a.createdAt.compareTo(b.createdAt);
  if (byDate != 0) return byDate;
  final byTitle = a.title.compareTo(b.title);
  return byTitle != 0 ? byTitle : a.id.compareTo(b.id);
}

/// [rules] sorted with [comparePenaltyRules] (a new list).
List<PenaltyRuleModel> sortPenaltyRules(Iterable<PenaltyRuleModel> rules) =>
    rules.toList()..sort(comparePenaltyRules);

/// The number shown next to each rule in the catalog (TAS-930): N for
/// `standard_N`, and custom rules numbered after the highest official one,
/// in [sorted] order. Keyed by rule id.
Map<String, int> penaltyRuleDisplayNumbers(List<PenaltyRuleModel> sorted) {
  var next =
      sorted
          .map((r) => officialRuleNumber(r.id) ?? 0)
          .fold<int>(0, (a, b) => a > b ? a : b) +
      1;
  return {for (final r in sorted) r.id: officialRuleNumber(r.id) ?? next++};
}

const List<StandardViolation> officialViolationsSchedule = [
  StandardViolation(
    id: 1,
    title: 'واقعة سرقة',
    defaultFine: 5000.0,
    action1: '5000 + (قيمة المسروقات) + block all',
    category: ViolationCategory.theft,
  ),
  StandardViolation(
    id: 2,
    title: 'العمل ببطاقة تعريف مخالفة',
    defaultFine: 5000.0,
    action1: '5,000',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 3,
    title: 'عمل فعل مخل داخل الفرع',
    defaultFine: 3000.0,
    action1: '3000 + block all',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 4,
    title: 'مشاجرة بين عميل ومندوب والمندوب على خطأ',
    defaultFine: 3000.0,
    action1: '3000 + block all',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 5,
    title: 'عدم حيازة (id)',
    defaultFine: 2000.0,
    repeatedFine: 3000.0,
    action1: '2,000',
    action2: '3,000',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 6,
    title: 'البيع داخل الصالة بدون إذن تسويق أو بدون إيفنت',
    defaultFine: 2000.0,
    repeatedFine: 3000.0,
    action1: '2,000',
    action2: '3,000',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 7,
    title: 'تعديل مساحات بدون إذن التسويق',
    defaultFine: 2000.0,
    repeatedFine: 3000.0,
    action1: '2,000',
    action2: '3,000',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 8,
    title: 'التحدث بطريقة غير لائقة مع التسويق',
    defaultFine: 2000.0,
    repeatedFine: 3000.0,
    action1: '2000 + block branch',
    action2: '3000 + block all',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 9,
    title: 'مشاجرة وتحدث بطريقة غير لائقة بالصالة مع الاستاف، أو مع مندوب',
    defaultFine: 1000.0,
    repeatedFine: 2000.0,
    action1: '1000 + block branch',
    action2: '2000 + block all',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 10,
    title: 'خروج صلاحيات من المندوب',
    defaultFine: 1000.0,
    repeatedFine: 2000.0,
    action1: 'غرامة وإرجاع البضاعة للشركة 1000',
    action2: 'غرامة وإرجاع البضاعة للشركة 2000',
    category: ViolationCategory.dataMissing,
  ),
  StandardViolation(
    id: 11,
    title: 'تغيير صلاحية الأطباق',
    defaultFine: 500.0,
    repeatedFine: 1000.0,
    action1: 'غرامة وإرجاع البضاعة للشركة 500',
    action2: '1,000',
    category: ViolationCategory.dataMissing,
  ),
  StandardViolation(
    id: 12,
    title: 'استخدام من التذوق',
    defaultFine: 500.0,
    repeatedFine: 1000.0,
    action1: '500 + block branch',
    action2: '1000 + block all',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 13,
    title: 'تصوير بدون إذن',
    defaultFine: 500.0,
    repeatedFine: 1000.0,
    action1: '500',
    action2: '1,000',
    category: ViolationCategory.unauthorizedPhotography,
  ),
  StandardViolation(
    id: 14,
    title: 'عدم إثبات الحضور والانصراف',
    defaultFine: 100.0,
    repeatedFine: 200.0,
    action1: '100',
    action2: '200',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 15,
    title: 'استخدام الهاتف داخل الصالة',
    defaultFine: 100.0,
    repeatedFine: 200.0,
    action1: '100',
    action2: '200',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 16,
    title: 'بيع مندوب على بيعة مندوب آخر',
    defaultFine: 100.0,
    repeatedFine: 200.0,
    action1: '100',
    action2: '200',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 17,
    title: 'وجود محادثات جانبية داخل الصالة',
    defaultFine: 100.0,
    repeatedFine: 200.0,
    action1: '100',
    action2: '200',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 18,
    title: 'عدم ارتداء مهمات الجودة بيع مفتوح',
    defaultFine: 100.0,
    repeatedFine: 200.0,
    action1: '100',
    action2: '200',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 19,
    title: 'الحصول على بريك أو إذن صلاة بدون إذن التسويق',
    defaultFine: 100.0,
    repeatedFine: 200.0,
    action1: '100',
    action2: '200',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 20,
    title: 'مخالفة وقت إذن البريك وإذن الصالة',
    defaultFine: 100.0,
    repeatedFine: 200.0,
    action1: '100',
    action2: '200',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 21,
    title: 'البيع بصوت عالٍ داخل الصالة',
    defaultFine: 100.0,
    repeatedFine: 200.0,
    action1: '100',
    action2: '200',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 23,
    title: 'عدم ارتداء (id)',
    defaultFine: 100.0,
    repeatedFine: 400.0,
    action1: '100',
    action2: '400',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 24,
    title: 'مخالفة الزي الرسمي',
    defaultFine: 100.0,
    repeatedFine: 400.0,
    action1: '100',
    action2: '400',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 25,
    title: 'تزوير شهادة صحية',
    defaultFine: 1000.0,
    repeatedFine: 2000.0,
    action1: '1,000',
    action2: '2,000',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 26,
    title: 'تزوير في البرنت التأميني',
    defaultFine: 20000.0,
    action1: '20,000',
    category: ViolationCategory.protocolBreach,
  ),
  StandardViolation(
    id: 27,
    title: 'إدخال بيانات بالخطأ علي برنامج المناديب',
    defaultFine: 200.0,
    repeatedFine: 400.0,
    action1: '200',
    action2: '400',
    category: ViolationCategory.dataMissing,
  ),
  StandardViolation(
    id: 28,
    title: 'تزييف موقع الحضور والانصراف (Fake GPS)',
    defaultFine: 200.0,
    repeatedFine: 500.0,
    action1: '200',
    action2: '500',
    category: ViolationCategory.protocolBreach,
  ),
];

/// The action the schedule prescribes for [violation] (TAS-404), e.g.
/// `3000 + block all`. Shown read-only next to the form; it is no longer
/// copied into «تفاصيل الواقعة», which the delegate receives as the reason.
///
/// Returns null when the action only repeats the fine amount (most rows are
/// just «200»), because the form already shows the fine.
String? prescribedActionFor(
  StandardViolation violation, {
  required bool repeated,
}) {
  final String action;
  if (repeated) {
    final a2 = violation.action2?.trim() ?? '';
    action = a2.isNotEmpty ? a2 : violation.action1.trim();
  } else {
    action = violation.action1.trim();
  }
  if (action.isEmpty) return null;
  if (RegExp(r'^[\d٠-٩,.\s]+(ج\.م)?$').hasMatch(action)) return null;
  return action;
}

/// The official schedule row whose title matches a saved penalty title
/// (the «(مخالفة مكررة)» suffix is ignored). Null when there is none.
StandardViolation? officialViolationForTitle(String title) {
  final clean = title.replaceAll('(مخالفة مكررة)', '').trim().toLowerCase();
  if (clean.isEmpty) return null;
  for (final v in officialViolationsSchedule) {
    if (v.title.trim().toLowerCase() == clean) return v;
  }
  return null;
}

/// The schedule action for a violation as the person sees it (TAS-404), used
/// by both the penalty form and the penalty details so they never disagree.
///
/// The form usually holds a row built from `penalty_rules`
/// ([StandardViolation.fromRule]), whose `action1` is only the fine, so the
/// action is looked up in the official schedule by title first; the row
/// itself is the fallback for a title the schedule does not have.
String? scheduleActionFor(
  StandardViolation violation, {
  required bool repeated,
}) {
  final official = officialViolationForTitle(violation.title);
  return prescribedActionFor(official ?? violation, repeated: repeated);
}
