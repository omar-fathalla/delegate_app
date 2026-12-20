import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:flutter/foundation.dart';

/// Reads `company_payroll_configs/{companyId}` (or throws). Only `timeZone`
/// and `currency` are used.
typedef CompanyZoneConfigRead =
    Future<Map<String, dynamic>?> Function(String companyId);

/// TAS-740: the IANA zone of each company, for «today» in Live Tracking and
/// the attendance it pulls in. Rule in [CompanyClock.zoneFor].
///
/// Like [CompanyCurrencyCache], a failed read (rules, offline) or an empty
/// id is Africa/Cairo: the behaviour before TAS-740, never a broken screen.
class CompanyTimeZoneCache extends ChangeNotifier {
  CompanyTimeZoneCache({CompanyZoneConfigRead? read})
    : _read = read ?? _readFirestore;

  final CompanyZoneConfigRead _read;
  final Map<String, String> _known = {};
  final Map<String, Future<void>> _loading = {};
  bool _disposed = false;

  static Future<Map<String, dynamic>?> _readFirestore(String companyId) async {
    final doc = await FirebaseFirestore.instance
        .collection('company_payroll_configs')
        .doc(companyId)
        .get();
    return doc.data();
  }

  /// The zone of [companyId]; Africa/Cairo until it is read.
  String of(String companyId) =>
      _known[companyId.trim()] ?? CompanyClock.cairoZone;

  /// Whether [companyId] was read (or failed and fell back to Cairo).
  bool isKnown(String companyId) => _known.containsKey(companyId.trim());

  /// Reads every company not read yet, once. Notifies when any is read.
  /// Safe to call from `build`.
  Future<void> ensure(Iterable<String> companyIds) async {
    final ids = {
      for (final id in companyIds)
        if (id.trim().isNotEmpty && !_known.containsKey(id.trim())) id.trim(),
    };
    if (ids.isEmpty) return;
    var started = false;
    final waits = [
      for (final id in ids)
        _loading[id] ??= () {
          started = true;
          return _load(id);
        }(),
    ];
    await Future.wait(waits);
    if (started && !_disposed) notifyListeners();
  }

  /// The zone of [companyId] once it is read.
  Future<String> resolve(String companyId) async {
    await ensure([companyId]);
    return of(companyId);
  }

  Future<void> _load(String id) async {
    String zone;
    try {
      final data = await _read(id);
      zone = CompanyClock.zoneFor(
        timeZone: data?['timeZone'],
        currency: data?['currency'],
      );
    } catch (_) {
      zone = CompanyClock.cairoZone;
    }
    _known[id] = zone;
    _loading.remove(id);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
