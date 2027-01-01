import 'dart:convert';
import 'dart:io';

import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_repository.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An unfinished papers form as kept on the device.
class FathallaSavedDraft {
  const FathallaSavedDraft({
    required this.info,
    required this.papers,
    required this.ids,
  });

  final FathallaPersonalInfo info;
  final FathallaPapers papers;
  final FathallaRequestIds ids;
}

/// Keeps the form of one user and one company on the device (the website does
/// the same). The picked files are copied, because the picker's own copies are
/// temporary. In a browser only the text is kept. A delegate who already works
/// in the company ([delegateUid], TAS-1193) has a form of their own.
class FathallaDraftStore {
  FathallaDraftStore({
    required String userUid,
    required String companyUID,
    String? delegateUid,
    this.debugDirectory,
  }) : _id = [
         userUid,
         companyUID,
         ?delegateUid,
       ].join('_').replaceAll(RegExp(r'[^\w-]'), '_');

  final String _id;

  /// Tests only: replaces the app's private folder.
  final Directory? debugDirectory;

  String get _key => 'fathalla_draft_v1_$_id';

  Future<Directory> _dir() async {
    final root = debugDirectory ?? await getApplicationSupportDirectory();
    return Directory('${root.path}/fathalla_draft/$_id');
  }

  Future<FathallaSavedDraft?> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return null;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final files = <FathallaPaper, FathallaPaperFile>{};
      final saved = (j['files'] as Map?) ?? const {};
      if (!kIsWeb && saved.isNotEmpty) {
        final dir = await _dir();
        for (final p in FathallaPaper.values) {
          final f = saved[p.key];
          if (f is! Map) continue;
          final file = File('${dir.path}/${f['stored']}');
          if (!file.existsSync()) continue;
          files[p] = FathallaPaperFile(
            file: XFile(file.path),
            name: f['name'].toString(),
            secondOption: f['second'] == true,
          );
        }
        await _dropUnused(files.values);
      }
      return FathallaSavedDraft(
        info: FathallaPersonalInfo.fromJson(
          Map<String, dynamic>.from(j['info'] as Map),
        ),
        papers: FathallaPapers(
          files: files,
          receiptCode: j['receiptCode']?.toString() ?? '',
          electronicCode: j['electronicCode']?.toString() ?? '',
          deductedFromCompany: j['deducted'] == true,
        ),
        ids: FathallaRequestIds(
          request: j['requestId'] as String,
          delegate: j['delegateId'] as String,
        ),
      );
    } catch (e) {
      debugPrint('TAS-1190 draft not read: $e');
      return null;
    }
  }

  /// Copies a picked file into the draft folder and returns the kept copy.
  Future<FathallaPaperFile> keep(
    FathallaPaper paper,
    FathallaPaperFile picked,
  ) async {
    if (kIsWeb) return picked;
    try {
      final dir = await _dir();
      await dir.create(recursive: true);
      // A new name each time, so an image cache never shows the old file.
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final ext = fathallaFileExtension(picked.name);
      final path = '${dir.path}/${paper.key}_$stamp.$ext';
      await File(path).writeAsBytes(await picked.file.readAsBytes());
      return FathallaPaperFile(
        file: XFile(path),
        name: picked.name,
        secondOption: picked.secondOption,
      );
    } catch (e) {
      debugPrint('TAS-1190 draft file not kept: $e');
      return picked;
    }
  }

  Future<void> save(FathallaSavedDraft d) async {
    try {
      await (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode({
          'info': d.info.toJson(),
          'receiptCode': d.papers.receiptCode,
          'electronicCode': d.papers.electronicCode,
          'deducted': d.papers.deductedFromCompany,
          'requestId': d.ids.request,
          'delegateId': d.ids.delegate,
          'files': {
            for (final MapEntry(key: p, value: f) in d.papers.files.entries)
              p.key: {
                'stored': f.file.path.split('/').last,
                'name': f.name,
                'second': f.secondOption,
              },
          },
        }),
      );
    } catch (e) {
      debugPrint('TAS-1190 draft not saved: $e');
    }
  }

  /// Replaced files are dropped here, when the draft opens, never while the
  /// form is adding one.
  Future<void> _dropUnused(Iterable<FathallaPaperFile> used) async {
    final dir = await _dir();
    if (!dir.existsSync()) return;
    final keep = {for (final f in used) f.file.path.split('/').last};
    for (final f in dir.listSync().whereType<File>()) {
      if (!keep.contains(f.path.split('/').last)) f.deleteSync();
    }
  }

  Future<void> clear() async {
    try {
      await (await SharedPreferences.getInstance()).remove(_key);
      if (kIsWeb) return;
      final dir = await _dir();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    } catch (e) {
      debugPrint('TAS-1190 draft not cleared: $e');
    }
  }
}
