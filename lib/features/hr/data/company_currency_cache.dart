import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/hr/domain/entities/payroll_currency.dart';
import 'package:flutter/foundation.dart';

/// Reads `company_payroll_configs/{companyId}.currency` (or throws).
typedef CompanyCurrencyRead = Future<Object?> Function(String companyId);

/// TAS-755: the currency label of each company, for screens that only show
/// money (penalties). Source of truth: `company_payroll_configs/{id}.currency`
/// (TAS-733), never `penalty.currency` (older penalties all say `EGP`;
/// TAS-767 writes the company currency on new ones, no backfill).
///
/// Unlike the payroll estimate (`DelegatePayrollSource._config`, which
/// throws on purpose), a failed read here is [PayrollCurrency.egp]: the
/// rules do not let every role read the config (marketing, for one), and a
/// label must never break the screen. No amount is converted or computed.
class CompanyCurrencyCache extends ChangeNotifier {
  CompanyCurrencyCache({CompanyCurrencyRead? read})
    : _read = read ?? _readFirestore;

  final CompanyCurrencyRead _read;
  final Map<String, PayrollCurrency> _known = {};
  final Map<String, Future<void>> _loading = {};
  bool _disposed = false;

  static Future<Object?> _readFirestore(String companyId) async {
    final doc = await FirebaseFirestore.instance
        .collection('company_payroll_configs')
        .doc(companyId)
        .get();
    return doc.data()?['currency'];
  }

  /// The currency of [companyId]; EGP until it is read, and for an empty id.
  PayrollCurrency of(String companyId) =>
      _known[companyId.trim()] ?? PayrollCurrency.egp;

  /// Reads every company not read yet, once. Notifies when any is read.
  /// Safe to call from `build`: the reads finish later. A read already
  /// running is waited for, not started again.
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

  /// TAS-767: the currency of [companyId] once it is read (for a value that
  /// is written, e.g. `penalty.currency`). EGP for an empty id or a failed
  /// read, like [of].
  Future<PayrollCurrency> resolve(String companyId) async {
    await ensure([companyId]);
    return of(companyId);
  }

  Future<void> _load(String id) async {
    PayrollCurrency currency;
    try {
      currency = PayrollCurrency.fromCode(await _read(id));
    } catch (_) {
      currency = PayrollCurrency.egp;
    }
    _known[id] = currency;
    _loading.remove(id);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
