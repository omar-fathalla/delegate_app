import 'dart:convert';
import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import 'file_download_helper_stub.dart'
    if (dart.library.html) 'file_download_helper_web.dart'
    if (dart.library.io) 'file_download_helper_io.dart';

abstract class FileDownloadHelper {
  /// Tests set this to read what [downloadString] would save, instead of
  /// writing a file (TAS-912). Always null in the app, and ignored outside
  /// debug builds.
  @visibleForTesting
  static Future<void> Function({
    required String content,
    required String fileName,
    String? shareText,
  })?
  debugDownloadStringOverride;

  static Future<void> downloadBytes({
    required List<int> bytes,
    required String fileName,
    String mimeType = 'text/csv;charset=utf-8',
    String? shareText,
  }) =>
      downloadFileImpl(
        bytes: bytes,
        fileName: fileName,
        mimeType: mimeType,
        shareText: shareText,
      );

  static Future<void> downloadString({
    required String content,
    required String fileName,
    String mimeType = 'text/csv;charset=utf-8',
    String? shareText,
  }) {
    final override = debugDownloadStringOverride;
    // Test-only: ignored in release builds even if something sets it.
    if (kDebugMode && override != null) {
      return override(
        content: content,
        fileName: fileName,
        shareText: shareText,
      );
    }
    final bytes = utf8.encode(content);
    return downloadBytes(
      bytes: bytes,
      fileName: fileName,
      mimeType: mimeType,
      shareText: shareText,
    );
  }
}
