import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/widgets/app_snack_bar.dart';
import 'package:delegate_app/features/hr/data/company_currency_cache.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

/// TAS-320 / TAS-424: the company supervisor (= the company's HR admin)
/// records a penalty on a delegate of its company. There is no "supervisor
/// delegate" (user decision 2026-11-28): a delegate never sees this sheet.
/// The server (`createSupervisorPenalty`) checks the role and the company,
/// issues the penalty at once and the payroll deducts it.

/// TAS-567: the text shown in the sheet for a failed createSupervisorPenalty.
/// Only the codes the callable throws with its own Arabic message show that
/// message. A raw Firebase message ("UNAVAILABLE", "Sign in required.") is
/// never shown. A slow or broken reply does not say "try again" blindly:
/// the penalty may already be written. A retry from the same open sheet is
/// safe (same `requestId`, TAS-580); reopening the sheet is a new request.
@visibleForTesting
String supervisorPenaltyErrorMessage(
  FirebaseFunctionsException e,
  AppLocalizations l10n,
) {
  switch (e.code) {
    case 'permission-denied':
    case 'invalid-argument':
    case 'not-found':
    // TAS-580: request_conflict (same request, different data), Arabic text.
    case 'failed-precondition':
      final m = e.message?.trim() ?? '';
      return m.isNotEmpty ? m : l10n.penSupFailed;
    case 'unauthenticated':
      return l10n.penSupSessionExpired;
    case 'unavailable':
      return l10n.penSupNoInternet;
    default:
      return l10n.penSupUnsure;
  }
}

class SupervisorPenaltySheet extends StatefulWidget {
  final Delegate delegate;
  final Delegate supervisor;

  /// Test seam: replaces the callable.
  final Future<void> Function(Map<String, dynamic> payload)? submitOverride;

  /// Test seam (TAS-755): the company currency source. The sheet owns and
  /// disposes the default one only.
  final CompanyCurrencyCache? currencies;

  const SupervisorPenaltySheet({
    super.key,
    required this.delegate,
    required this.supervisor,
    this.submitOverride,
    this.currencies,
  });

  static const double maxFine = 10000;

  /// Who sees «إضافة جزاء»: the company supervisor or HR (staff roles
  /// `admin` / `hr`), on a delegate of its own company. Never a delegate,
  /// whatever its `position` (TAS-424). [backend: createSupervisorPenalty]
  static bool canAdd({required Delegate? viewer, required Delegate target}) {
    if (viewer == null) return false;
    if (viewer.role != UserRole.admin && viewer.role != UserRole.hr) {
      return false;
    }
    if (viewer.companyUID.isEmpty || viewer.companyUID != target.companyUID) {
      return false;
    }
    return viewer.uid != target.uid;
  }

  static Future<bool?> show(
    BuildContext context, {
    required Delegate delegate,
    required Delegate supervisor,
  }) {
    final isDesktop = MediaQuery.of(context).size.width > 768;
    if (isDesktop) {
      return showDialog<bool>(
        context: context,
        builder: (_) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SupervisorPenaltySheet(
              delegate: delegate,
              supervisor: supervisor,
            ),
          ),
        ),
      );
    }
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          SupervisorPenaltySheet(delegate: delegate, supervisor: supervisor),
    );
  }

  @override
  State<SupervisorPenaltySheet> createState() => _SupervisorPenaltySheetState();
}

class _SupervisorPenaltySheetState extends State<SupervisorPenaltySheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  ViolationCategory _category = ViolationCategory.protocolBreach;
  bool _submitting = false;

  /// TAS-432: the refusal shows inside the sheet; a SnackBar would sit under
  /// the modal sheet where nobody sees it.
  String? _error;

  /// TAS-580: one id per request. A retry of the same data (slow reply,
  /// timeout) sends the same id, so the server writes one penalty. Any edit
  /// after a failed try is a new request with a new id.
  String _requestId = const Uuid().v4();
  String? _lastSentKey;

  /// TAS-755: the amount label is in the delegate's company currency
  /// («Penalty amount (AED)»); EGP until read or when it cannot be read.
  late final CompanyCurrencyCache _currencies =
      widget.currencies ?? CompanyCurrencyCache();

  void _onCurrencies() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _currencies.addListener(_onCurrencies);
    _currencies.ensure([widget.delegate.companyUID]);
  }

  @override
  void dispose() {
    _currencies.removeListener(_onCurrencies);
    if (widget.currencies == null) _currencies.dispose();
    _title.dispose();
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false) || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final payload = <String, dynamic>{
      'organizationUID': widget.delegate.organizationUID,
      'companyUID': widget.delegate.companyUID,
      'targetDelegateId': widget.delegate.uid,
      'title': _title.text.trim(),
      'category': _category.toFirestoreString(),
      'incidentDescription': _description.text.trim(),
      'fineAmount': double.parse(_amount.text.trim()),
    };
    final key = payload.values.join('|');
    if (_lastSentKey != null && _lastSentKey != key) {
      _requestId = const Uuid().v4();
    }
    _lastSentKey = key;
    payload['requestId'] = _requestId;
    try {
      if (widget.submitOverride != null) {
        await widget.submitOverride!(payload);
      } else {
        await FirebaseFunctions.instanceFor(
          region: 'us-central1',
        ).httpsCallable('createSupervisorPenalty').call(payload);
      }
      if (!mounted) return;
      AppSnackBar.showSuccess(
        context,
        AppLocalizations.of(context)!.penSupRecorded,
      );
      Navigator.of(context).pop(true);
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = supervisorPenaltyErrorMessage(
          e,
          AppLocalizations.of(context)!,
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        // TAS-580: a retry from this open sheet reuses the requestId.
        _error = AppLocalizations.of(context)!.penSupRetry;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDesktop = MediaQuery.of(context).size.width > 768;
    final name = widget.delegate.fullName.isNotEmpty
        ? widget.delegate.fullName
        : '${widget.delegate.firstName} ${widget.delegate.lastName}'.trim();

    final body = Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.gavel_rounded, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppLocalizations.of(context)!.penSupAddTitle(name),
                  key: const Key('supervisor_penalty_title_text'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            AppLocalizations.of(context)!.penSupInfo,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<ViolationCategory>(
            key: const Key('supervisor_penalty_category'),
            initialValue: _category,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.penSupCategory,
              prefixIcon: const Icon(Icons.category_rounded),
            ),
            items: [
              for (final c in ViolationCategory.values)
                DropdownMenuItem(
                  value: c,
                  child: Text(
                    c.localizedName(AppLocalizations.of(context)!),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _submitting
                ? null
                : (v) => setState(() => _category = v ?? _category),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('supervisor_penalty_title'),
            controller: _title,
            enabled: !_submitting,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.penSupReason,
              prefixIcon: const Icon(Icons.edit_note_rounded),
            ),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.length < 2) {
                return AppLocalizations.of(context)!.penSupReasonRequired;
              }
              if (t.length > 120) {
                return AppLocalizations.of(context)!.penSupReasonTooLong;
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('supervisor_penalty_amount'),
            controller: _amount,
            enabled: !_submitting,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.penSupAmount(
                _currencies
                    .of(widget.delegate.companyUID)
                    .label(AppLocalizations.of(context)!),
              ),
              prefixIcon: const Icon(Icons.payments_rounded),
            ),
            validator: (v) {
              final n = double.tryParse((v ?? '').trim());
              if (n == null || n <= 0) {
                return AppLocalizations.of(context)!.penSupAmountPositive;
              }
              if (n > SupervisorPenaltySheet.maxFine) {
                return AppLocalizations.of(context)!.penSupAmountMax(
                  SupervisorPenaltySheet.maxFine.toStringAsFixed(0),
                  _currencies
                      .of(widget.delegate.companyUID)
                      .label(AppLocalizations.of(context)!),
                );
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('supervisor_penalty_description'),
            controller: _description,
            enabled: !_submitting,
            maxLines: 3,
            maxLength: 1000,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.penSupDetails,
              prefixIcon: const Icon(Icons.notes_rounded),
            ),
          ),
          if (_error != null) ...[
            Text(
              _error!,
              key: const Key('supervisor_penalty_error'),
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: cs.error),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: Text(AppLocalizations.of(context)!.cancel),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('supervisor_penalty_submit'),
                    onPressed: _submitting ? null : _submit,
                    icon: _submitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.gavel_rounded),
                    label: Text(AppLocalizations.of(context)!.penSupSubmit),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (isDesktop) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: SingleChildScrollView(child: body),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 10,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4.5,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: cs.outlineVariant.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            body,
          ],
        ),
      ),
    );
  }
}
