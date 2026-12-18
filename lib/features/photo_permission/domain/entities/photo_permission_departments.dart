import 'package:delegate_app/l10n/app_localizations.dart';

/// The departments a photo permission can be requested for.
///
/// TAS-758: the value saved on the permission (`department`) stays the
/// Arabic text older builds already save and show ([storedValue]), so old
/// apps, saved marketing filters and Maestro flows keep working. Every
/// screen shows the department through [photoDepartmentLabel], which
/// translates the known values and shows any other text (an older or a
/// hand-set department, such as «Arrivals Hall») as it is. The Arabic
/// labels drop the lone «و» of two stored values (TAS-340 font issue).
/// A per-company department list is a separate feature.
enum PhotoPermissionDepartment {
  general('عام'),
  canned('معلبات'),
  spices('عطارة'),
  groceryFrozen('بقالة و مجمدات'),
  sweets('حلويات'),
  detergents('منظفات'),
  beauty('تجميل'),
  paper('ورقيات'),
  computers('الكمبيوتر ومستلزماته'),
  clothingFurnishings('قسم الملابس و المفروشات'),
  homeAppliances('ادوات واجهزة منزلية');

  const PhotoPermissionDepartment(this.storedValue);

  /// The text saved in Firestore for this department.
  final String storedValue;

  /// The department a saved value stands for: its stored text, or its
  /// [name] (so a later switch to plain keys reads the same way).
  static PhotoPermissionDepartment? fromStored(String? value) {
    final v = value?.trim();
    if (v == null || v.isEmpty) return null;
    for (final d in values) {
      if (d.storedValue == v || d.name == v) return d;
    }
    return null;
  }

  String label(AppLocalizations l10n) => switch (this) {
    general => l10n.photoDeptGeneral,
    canned => l10n.photoDeptCanned,
    spices => l10n.photoDeptSpices,
    groceryFrozen => l10n.photoDeptGroceryFrozen,
    sweets => l10n.photoDeptSweets,
    detergents => l10n.photoDeptDetergents,
    beauty => l10n.photoDeptBeauty,
    paper => l10n.photoDeptPaper,
    computers => l10n.photoDeptComputers,
    clothingFurnishings => l10n.photoDeptClothingFurnishings,
    homeAppliances => l10n.photoDeptHomeAppliances,
  };
}

/// The department to pick first in a new request.
const PhotoPermissionDepartment kDefaultPhotoPermissionDepartment =
    PhotoPermissionDepartment.general;

/// The stored values of every department, in menu order («General» first).
final List<String> kPhotoPermissionDepartments = [
  for (final d in PhotoPermissionDepartment.values) d.storedValue,
];

/// A saved department in the app language; unknown text is shown as is.
String photoDepartmentLabel(AppLocalizations l10n, String department) =>
    PhotoPermissionDepartment.fromStored(department)?.label(l10n) ??
    department.trim();
