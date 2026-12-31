/// User-facing copy for [checkDelegateDuplicate].
///
/// Cross-company wording is copied from the web admin key
/// `form.nationalityIDExistsInCompany` in youssefathalla/tashil
/// `src/assets/i18n/ar.json` (line 773), used by
/// `personal-info-step.ts` (getNationalityIdErrorMessage, lines 160–164).
/// Mohamed asked to also tell the user to delete the delegate from that
/// company first, so that sentence is appended.
class DelegateDuplicateResult {
  final bool duplicate;
  final String? reason;
  final String? companyName;

  /// TAS-1143: `nationalId` or `phoneNumber`; null from an older function.
  final String? field;

  bool get isPhone => field == 'phoneNumber';

  const DelegateDuplicateResult({
    required this.duplicate,
    this.reason,
    this.companyName,
    this.field,
  });

  factory DelegateDuplicateResult.fromMap(Map<dynamic, dynamic> data) {
    return DelegateDuplicateResult(
      duplicate: data['duplicate'] == true,
      reason: data['reason']?.toString(),
      companyName: data['companyName']?.toString(),
      field: data['field']?.toString(),
    );
  }

  /// Arabic message to show in the app. Returns null when not a duplicate.
  String? message() {
    if (!duplicate) return null;
    if (reason == 'another_company') {
      final name = (companyName ?? '').trim();
      if (isPhone) {
        return name.isEmpty
            ? 'رقم الموبايل مسجل بالفعل في شركة أخرى.'
            : 'رقم الموبايل مسجل بالفعل في شركة: $name.';
      }
      if (name.isNotEmpty) {
        return 'مسجل بالفعل في شركة: $name. يرجى حذفه منها أولاً.';
      }
      return 'مسجل بالفعل في شركة أخرى. يرجى حذفه منها أولاً.';
    }
    if (isPhone) return 'رقم الموبايل مسجل بالفعل لمندوب آخر في هذه الشركة.';
    return 'يوجد مندوب بهذا الرقم القومي أو رقم الهاتف مسجل بالفعل في هذه الشركة.';
  }
}
