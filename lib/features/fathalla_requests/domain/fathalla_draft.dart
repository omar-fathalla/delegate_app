import 'package:image_picker/image_picker.dart' show XFile;
import 'package:delegate_app/core/utils/receipt_code.dart';
import 'package:delegate_app/features/auth/domain/delegate_login_validator.dart';

/// TAS-1190: the papers form of the base chain («فتح الله ماركت»), the same
/// data and rules as the website's «إضافة مندوب» (com-add-delegate.ts).

/// The seven papers, in the order the website stores them. [key] is the
/// `documentKey` and the Storage folder.
enum FathallaPaper {
  personalPhoto('personalPhoto', maxMb: 5),
  nationalId('nationalityId', maxMb: 10),
  authorizationLetter('authorizationLetter', maxMb: 15),
  insurance('insuranceLetter', maxMb: 15),
  health('healthCertificate', maxMb: 15),
  paymentReceipt('paymentReceipt', maxMb: 10),
  electronicReceipt('electronicPaymentReceipt', maxMb: 15);

  const FathallaPaper(this.key, {required this.maxMb});

  final String key;
  final int maxMb;

  bool get hasCode => this == paymentReceipt || this == electronicReceipt;

  /// Insurance: letter or S1. Health: certificate or its receipt.
  bool get hasVariant => this == insurance || this == health;

  /// The stored `variant` of the first and the second option.
  (String, String) get variants => switch (this) {
    insurance => ('letter', 's1'),
    health => ('certificate', 'receipt'),
    _ => ('', ''),
  };
}

/// File types the website accepts.
const kFathallaPaperExtensions = ['jpg', 'jpeg', 'png', 'webp', 'pdf'];

/// The 27 governorates, spelled as the website stores them.
const kFathallaCities = [
  'القاهرة', 'الإسكندرية', 'الجيزة', 'القليوبية', 'الشرقية', 'المنوفية', //
  'البحيرة', 'الغربية', 'الدقهلية', 'كفر الشيخ', 'دمياط', 'بورسعيد',
  'الإسماعيلية', 'السويس', 'الفيوم', 'بني سويف', 'المنيا', 'أسيوط', 'سوهاج',
  'قنا', 'الأقصر', 'أسوان', 'البحر الأحمر', 'الوادي الجديد', 'مطروح',
  'شمال سيناء', 'جنوب سيناء',
];

/// The electronic payment receipt is always for this amount.
const kFathallaElectronicFee = 500;

/// The delegate price for a company [type], from 2027 on (the website's
/// `delegatePriceToday`).
int fathallaDelegatePrice(String? type) => switch (type) {
  'Advertising' => 600,
  'Product' => 1000,
  'Recruitment' => 500,
  _ => 100,
};

String fathallaFileExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

enum FathallaFileProblem { type, size, empty }

/// Why [name] with [bytes] cannot be used where [maxMb] is the limit, or null.
FathallaFileProblem? fathallaFileProblem(int maxMb, String name, int bytes) {
  if (!kFathallaPaperExtensions.contains(fathallaFileExtension(name))) {
    return FathallaFileProblem.type;
  }
  if (bytes <= 0) return FathallaFileProblem.empty;
  if (bytes > maxMb * 1024 * 1024) return FathallaFileProblem.size;
  return null;
}

/// Step 1. Text is as typed; the getters give what is checked and sent.
class FathallaPersonalInfo {
  const FathallaPersonalInfo({
    this.firstName = '',
    this.middleName = '',
    this.lastName = '',
    this.motherName = '',
    this.nationalId = '',
    this.phone = '',
    this.gender = 'Male',
    this.city = '',
  });

  factory FathallaPersonalInfo.fromJson(Map<String, dynamic> j) {
    String s(String k) => j[k]?.toString() ?? '';
    return FathallaPersonalInfo(
      firstName: s('firstName'),
      middleName: s('middleName'),
      lastName: s('lastName'),
      motherName: s('motherName'),
      nationalId: s('nationalId'),
      phone: s('phone'),
      gender: s('gender') == 'Female' ? 'Female' : 'Male',
      city: kFathallaCities.contains(s('city')) ? s('city') : '',
    );
  }

  final String firstName;
  final String middleName;
  final String lastName;
  final String motherName;
  final String nationalId;
  final String phone;

  /// `Male` or `Female`, as the website stores it.
  final String gender;
  final String city;

  /// These details with the ID and the mobile of [other].
  FathallaPersonalInfo withIdentityOf(FathallaPersonalInfo other) =>
      FathallaPersonalInfo(
        firstName: firstName,
        middleName: middleName,
        lastName: lastName,
        motherName: motherName,
        nationalId: other.nationalId,
        phone: other.phone,
        gender: gender,
        city: city,
      );

  Map<String, dynamic> toJson() => {
    'firstName': firstName,
    'middleName': middleName,
    'lastName': lastName,
    'motherName': motherName,
    'nationalId': nationalId,
    'phone': phone,
    'gender': gender,
    'city': city,
  };

  bool get isEmpty =>
      '$firstName$middleName$lastName$motherName$nationalId$phone$city'
          .trim()
          .isEmpty;

  String get cleanNationalId => normalizeNationalId(nationalId);
  String get cleanPhone => normalizeEgyptianPhone(phone);

  /// The middle name, mother's name and city are optional with an Emirates
  /// ID (TAS-817).
  bool get isEmirates =>
      cleanNationalId.length == 15 && cleanNationalId.startsWith('784');

  bool get isValid =>
      nameProblem(firstName, required: true) == null &&
      nameProblem(lastName, required: true) == null &&
      nameProblem(middleName, required: !isEmirates) == null &&
      nameProblem(motherName, required: !isEmirates) == null &&
      isPlausibleNewDelegateId(nationalId) &&
      isDelegateMobile(phone) &&
      (isEmirates || city.isNotEmpty);

  /// First, middle and last name, lower-cased like the website.
  String get fullName => [
    firstName,
    middleName,
    lastName,
  ].map(fathallaName).where((s) => s.isNotEmpty).join(' ');

  static FathallaNameProblem? nameProblem(
    String value, {
    required bool required,
  }) {
    final v = value.trim();
    if (v.isEmpty) return required ? FathallaNameProblem.missing : null;
    return v.length < 2 ? FathallaNameProblem.short : null;
  }
}

enum FathallaNameProblem { missing, short }

/// The website's `normalizeName`.
String fathallaName(String? v) => (v ?? '').trim().toLowerCase();

/// One picked file. [secondOption]: S1 instead of the insurance letter, or
/// the health receipt instead of the certificate.
class FathallaPaperFile {
  const FathallaPaperFile({
    required this.file,
    required this.name,
    this.secondOption = false,
  });

  final XFile file;
  final String name;
  final bool secondOption;

  bool get isPdf => fathallaFileExtension(name) == 'pdf';
}

/// Step 2.
class FathallaPapers {
  const FathallaPapers({
    this.files = const {},
    this.receiptCode = '',
    this.electronicCode = '',
    this.deductedFromCompany = false,
  });

  final Map<FathallaPaper, FathallaPaperFile> files;
  final String receiptCode;
  final String electronicCode;

  /// «يخصم من الشركة»: no payment receipt and no code for it.
  final bool deductedFromCompany;

  FathallaPapers copyWith({
    Map<FathallaPaper, FathallaPaperFile>? files,
    String? receiptCode,
    String? electronicCode,
    bool? deductedFromCompany,
  }) => FathallaPapers(
    files: files ?? this.files,
    receiptCode: receiptCode ?? this.receiptCode,
    electronicCode: electronicCode ?? this.electronicCode,
    deductedFromCompany: deductedFromCompany ?? this.deductedFromCompany,
  );

  bool get isEmpty =>
      files.isEmpty && receiptCode.isEmpty && electronicCode.isEmpty;

  bool isRequired(FathallaPaper p) => switch (p) {
    FathallaPaper.personalPhoto ||
    FathallaPaper.nationalId ||
    FathallaPaper.electronicReceipt => true,
    FathallaPaper.paymentReceipt => !deductedFromCompany,
    _ => false,
  };

  /// The files that are sent: a receipt picked before «يخصم من الشركة» stays
  /// on the form but is not part of the request.
  Map<FathallaPaper, FathallaPaperFile> get sentFiles => {
    for (final p in FathallaPaper.values)
      if (files[p] != null &&
          !(p == FathallaPaper.paymentReceipt && deductedFromCompany))
        p: files[p]!,
  };

  List<FathallaPaper> get missing => [
    for (final p in FathallaPaper.values)
      if (isRequired(p) && files[p] == null) p,
  ];

  String? codeOf(FathallaPaper p) => switch (p) {
    FathallaPaper.paymentReceipt =>
      deductedFromCompany ? null : cleanReceiptCode(receiptCode),
    FathallaPaper.electronicReceipt => cleanReceiptCode(electronicCode),
    _ => null,
  };

  /// The codes of the request, once each.
  List<String> get codes =>
      {for (final p in FathallaPaper.values) ?codeOf(p)}.toList();

  FathallaCodeProblem? codeProblem(FathallaPaper p) {
    if (!p.hasCode ||
        (p == FathallaPaper.paymentReceipt && deductedFromCompany)) {
      return null;
    }
    final raw = p == FathallaPaper.paymentReceipt
        ? receiptCode
        : electronicCode;
    if (raw.trim().isEmpty) return FathallaCodeProblem.missing;
    final code = codeOf(p);
    if (code == null) return FathallaCodeProblem.format;
    final other = p == FathallaPaper.paymentReceipt
        ? FathallaPaper.electronicReceipt
        : FathallaPaper.paymentReceipt;
    return code == codeOf(other) ? FathallaCodeProblem.same : null;
  }

  bool get isValid =>
      missing.isEmpty &&
      FathallaPaper.values.every((p) => codeProblem(p) == null);
}

enum FathallaCodeProblem { missing, format, same }

/// Digits only, like the website's field, through the shared normalizer.
String? cleanReceiptCode(String raw) {
  final code = normalizeReceiptCode(raw);
  return code != null && RegExp(r'^\d+$').hasMatch(code) ? code : null;
}
