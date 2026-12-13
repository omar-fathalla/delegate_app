import 'package:delegate_app/l10n/app_localizations.dart';

/// Known retail chains. TAS-214: «بيت الجملة» contains the word «جملة», so it
/// must be matched before Gomla Market; every chain-name helper goes through
/// [chainKeyOf] so the order lives in one place.
enum ChainKey { fathalla, beitElGomla, gomla, zahran, carrefour, other }

ChainKey chainKeyOf(String raw) {
  final clean = raw.trim();
  final lower = clean.toLowerCase();
  if (lower.contains('fathalla') ||
      clean.contains('فتح الله') ||
      clean.contains('فتح_الله')) {
    return ChainKey.fathalla;
  }
  if (lower.contains('beit') ||
      clean.contains('بيت الجملة') ||
      clean.contains('بيت الجمله')) {
    return ChainKey.beitElGomla;
  }
  if (lower.contains('gomla') ||
      lower.contains('jomla') ||
      clean.contains('جملة') ||
      clean.contains('جمله')) {
    return ChainKey.gomla;
  }
  if (lower.contains('zahran') || clean.contains('زهران')) {
    return ChainKey.zahran;
  }
  if (lower.contains('carrefour') || clean.contains('كارفور')) {
    return ChainKey.carrefour;
  }
  return ChainKey.other;
}

/// Chain of a branch from its name prefix («Carrefour City Centre»,
/// «زهران - المعادي»), or null when the name does not start with a known
/// chain. Screens let this win over the organization name (TAS-865: one copy
/// for the supervisor sheet and the attendance screen).
ChainKey? chainKeyOfBranchPrefix(String? branchName) {
  final bLower = (branchName ?? '').trim().toLowerCase();
  if (bLower.isEmpty) return null;
  if (bLower.startsWith('جملة ماركت') ||
      bLower.startsWith('جمله ماركت') ||
      bLower.startsWith('gomla market') ||
      bLower.startsWith('jomla market')) {
    return ChainKey.gomla;
  }
  if (bLower.startsWith('فتح الله') || bLower.startsWith('fathalla')) {
    return ChainKey.fathalla;
  }
  if (bLower.startsWith('زهران') || bLower.startsWith('zahran')) {
    return ChainKey.zahran;
  }
  if (bLower.startsWith('كارفور') || bLower.startsWith('carrefour')) {
    return ChainKey.carrefour;
  }
  if (bLower.startsWith('بيت الجملة') || bLower.startsWith('beit')) {
    return ChainKey.beitElGomla;
  }
  return null;
}

/// Identity of a raw chain name for comparing and deduping (TAS-881): the
/// [ChainKey] name for a known chain («كارفور» and «Carrefour» match), the
/// trimmed raw name otherwise. Never shown to the user.
String chainCompareKey(String raw) {
  final key = chainKeyOf(raw);
  return key == ChainKey.other ? raw.trim() : 'chain:${key.name}';
}

/// Fixed Arabic/English display name for a raw chain name (no l10n needed).
/// Unknown names are returned trimmed, unchanged. [isArabic] is required
/// (TAS-881) so a new caller cannot forget the app language.
String chainDisplayName(String raw, {required bool isArabic}) =>
    chainDisplayNameOfKey(chainKeyOf(raw), raw, isArabic: isArabic);

/// Fixed Arabic/English display name of a known [key]; [ChainKey.other]
/// returns [raw] trimmed.
String chainDisplayNameOfKey(
  ChainKey key,
  String raw, {
  required bool isArabic,
}) {
  switch (key) {
    case ChainKey.fathalla:
      return isArabic ? 'فتح الله ماركت' : 'Fathalla Market';
    case ChainKey.beitElGomla:
      return isArabic ? 'بيت الجملة' : 'Beit El Gomla';
    case ChainKey.gomla:
      return isArabic ? 'جملة ماركت' : 'Gomla Market';
    case ChainKey.zahran:
      return isArabic ? 'زهران ماركت' : 'Zahran Market';
    case ChainKey.carrefour:
      return isArabic ? 'كارفور' : 'Carrefour';
    case ChainKey.other:
      return raw.trim();
  }
}

/// Maps a raw chain/organization name (data, any casing or script) to its
/// localized display name. Unknown names are returned trimmed, unchanged.
String localizeChainName(String raw, AppLocalizations? l10n) {
  final clean = raw.trim();
  if (l10n == null || clean.isEmpty) return clean;
  return localizeChainKey(chainKeyOf(clean), clean, l10n);
}

/// Localized display name of a known [key]; [ChainKey.other] returns [raw]
/// trimmed. For callers that found the chain another way (TAS-865: the
/// supervisor sheet reads it from the branch name prefix first).
String localizeChainKey(ChainKey key, String raw, AppLocalizations l10n) {
  final clean = raw.trim();
  switch (key) {
    case ChainKey.fathalla:
      return l10n.chainFathallaMarket;
    case ChainKey.beitElGomla:
      return l10n.chainBeitElGomla;
    case ChainKey.gomla:
      return l10n.chainGomlaMarket;
    case ChainKey.zahran:
      return l10n.chainZahranMarket;
    case ChainKey.carrefour:
      return l10n.chainCarrefour;
    case ChainKey.other:
      return clean;
  }
}

final _arabicChars = RegExp(r'[\u0600-\u06FF]');
final _latinChars = RegExp(r'[A-Za-z]');

/// Names are often stored bilingually ("مندوب تجريبي Test Delegate").
/// Returns the part written in the active script, or [fallback] if none.
String nameForLocale(
  String fullName,
  String fallback, {
  required bool isArabic,
}) {
  final words = fullName
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty);
  final match = isArabic ? _arabicChars : _latinChars;
  final picked = words.where((w) => match.hasMatch(w)).toList();
  if (picked.isEmpty) return fallback;
  return picked.join(' ');
}

String firstNameForLocale(
  String fullName,
  String fallback, {
  required bool isArabic,
}) {
  final n = nameForLocale(fullName, '', isArabic: isArabic);
  if (n.isEmpty) return fallback;
  final parts = n.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  // Compound Arabic first names: «عبد الرحمن», «أبو بكر», not «عبد».
  const prefixes = {'عبد', 'عبدال', 'أبو', 'ابو', 'أبي'};
  if (parts.length > 1 && prefixes.contains(parts.first)) {
    return '${parts[0]} ${parts[1]}';
  }
  return parts.first;
}
