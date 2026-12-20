import 'package:delegate_app/core/widgets/app_photo_image.dart';
import 'package:delegate_app/core/widgets/app_snack_bar.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/features/admin/presentation/utils/storage_intent_failure_text.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_profile_edit_repository.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/presentation/widgets/update_national_id_request_sheet.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// Supervisor screen to edit a delegate's name, phone, personal photo, and
/// ID-card images. The national ID number is requested separately for approval.
class EditDelegateProfileScreen extends StatefulWidget {
  final Delegate supervisor;
  final Delegate? delegate;
  final DelegateSubscriptionRequest? request;

  const EditDelegateProfileScreen({
    super.key,
    required this.supervisor,
    this.delegate,
    this.request,
  }) : assert(delegate != null || request != null);

  /// Tests only (TAS-903): a fake picker and repository.
  @visibleForTesting
  static ImagePicker? debugPickerOverride;
  @visibleForTesting
  static DelegateProfileEditRepository Function()? debugRepositoryOverride;

  @override
  State<EditDelegateProfileScreen> createState() =>
      _EditDelegateProfileScreenState();
}

class _EditDelegateProfileScreenState extends State<EditDelegateProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker =
      EditDelegateProfileScreen.debugPickerOverride ?? ImagePicker();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;

  XFile? _personalPhoto;
  Uint8List? _personalPhotoBytes;
  XFile? _idFront;
  Uint8List? _idFrontBytes;
  XFile? _idBack;
  Uint8List? _idBackBytes;
  bool _saving = false;

  String get _fullName =>
      widget.delegate?.fullName ?? widget.request?.fullName ?? '';
  String get _phone =>
      widget.delegate?.phoneNumber ?? widget.request?.phoneNumber ?? '';
  String get _nationalId =>
      widget.delegate?.nationalityID ?? widget.request?.nationalId ?? '';
  String get _companyUID =>
      widget.delegate?.companyUID ??
      widget.request?.companyUID ??
      widget.supervisor.companyUID;
  String get _delegateUid =>
      widget.delegate?.uid ?? widget.request?.existingDelegateUid ?? '';
  String? get _requestId => widget.request?.id;
  // TAS-331: path first (AppPhotoImage resolves Storage paths).
  String get _photoUrl =>
      widget.delegate?.personalPhotoUrl ??
      widget.request?.profileImageDisplay ??
      '';
  String get _frontUrl {
    final fromRequest = widget.request?.nationalIdFrontDisplay ?? '';
    if (fromRequest.isNotEmpty) return fromRequest;
    final docs = widget.delegate?.documents ?? const [];
    for (final d in docs) {
      if (d.documentKey == DocumentKey.nationalityId &&
          d.displayUrl.isNotEmpty) {
        return d.displayUrl;
      }
    }
    return '';
  }

  String get _backUrl {
    final fromRequest = widget.request?.nationalIdBackDisplay ?? '';
    if (fromRequest.isNotEmpty) return fromRequest;
    final docs = widget.delegate?.documents ?? const [];
    for (final d in docs) {
      if (d.documentKey == DocumentKey.nationalityId &&
          d.secondaryDisplayUrl.isNotEmpty) {
        return d.secondaryDisplayUrl;
      }
    }
    return '';
  }

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: _fullName);
    _phoneController = TextEditingController(text: _phone);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pick({
    required void Function(XFile file, Uint8List bytes) assign,
  }) async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    setState(() => assign(picked, bytes));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final nameChanged = name.isNotEmpty && name != _fullName.trim();
    final phoneChanged = phone.isNotEmpty && phone != _phone.trim();
    if (!nameChanged &&
        !phoneChanged &&
        _personalPhoto == null &&
        _idFront == null &&
        _idBack == null) {
      AppSnackBar.showError(
        context,
        AppLocalizations.of(context)!.editDlgNoChanges,
      );
      return;
    }

    setState(() => _saving = true);
    final repo =
        EditDelegateProfileScreen.debugRepositoryOverride?.call() ??
        DelegateProfileEditRepository();
    try {
      final result = await repo.saveProfile(
        companyUID: _companyUID,
        delegateUid: _delegateUid.isNotEmpty ? _delegateUid : null,
        requestId: _requestId,
        fullName: nameChanged ? name : null,
        phoneNumber: phoneChanged ? phone : null,
        personalPhoto: _personalPhoto,
        idFront: _idFront,
        idBack: _idBack,
      );
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      if (!result.saved) {
        // The upload intent was refused: nothing was saved. TAS-903: its
        // reason is shown in the app language.
        final reason = result.intentReason;
        AppSnackBar.showError(
          context,
          reason != null
              ? storageIntentFailureText(
                  l10n,
                  reason,
                  problemCode: result.problemCode,
                )
              : _editText(
                  l10n,
                  result.issue,
                  result.message,
                  l10n.editDlgSaveFailed,
                ),
        );
        return;
      }
      if (result.imagesFailed) {
        AppSnackBar.showError(
          context,
          _editText(
            l10n,
            result.issue,
            result.message,
            l10n.editDlgImagesFailed,
          ),
        );
        return;
      }
      // TAS-754: the success text is always the app-language one.
      AppSnackBar.showSuccess(context, l10n.editDlgSaved);
      Navigator.of(context).pop(true);
    } on DelegateProfileEditException catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      AppSnackBar.showError(
        context,
        _editText(l10n, e.issue, e.message, l10n.editDlgSaveFailed),
      );
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        AppLocalizations.of(context)!.editDlgSaveFailed,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _editText(
    AppLocalizations l10n,
    DelegateProfileEditIssue? issue,
    String? message,
    String fallback,
  ) => delegateProfileEditText(
    issue: issue,
    message: message,
    fallback: fallback,
    imageUnreadable: l10n.editDlgImageUnreadable,
    imagesFailed: l10n.editDlgImagesFailed,
    noChanges: l10n.editDlgNoChanges,
    textSavedImagesFailed: l10n.editDlgTextSavedImagesFailed,
  );

  Future<void> _openNationalIdSheet() async {
    final result = await UpdateNationalIdRequestSheet.show(
      context,
      supervisor: widget.supervisor,
      currentNationalId: _nationalId,
      companyUID: _companyUID,
      delegateUid: _delegateUid.isNotEmpty ? _delegateUid : null,
      requestId: _requestId,
      delegateName: _fullName,
    );
    if (result == true && mounted) {
      AppSnackBar.showSuccess(
        context,
        AppLocalizations.of(context)!.editDlgIdRequestSent,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.editDlgTitle)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          // TAS-960: the save button ends the page, with no FAB or
          // navigation bar under it; a snackbar that stays (TAS-593) would
          // cover it without the clearance.
          child: SnackBarClearance(
            builder: (context, clearance) => ListView(
              key: const Key('edit_delegate_list'),
              padding: EdgeInsetsDirectional.fromSTEB(
                16,
                16,
                16,
                32 + clearance,
              ),
              children: [
                Text(
                  _fullName.isNotEmpty ? _fullName : l10n.editDlgFallbackName,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                // TAS-640: kit fields (C-08) that still run in `validate()`.
                TashilTextFormField(
                  key: const Key('edit_delegate_name_field'),
                  controller: _nameController,
                  label: l10n.fullName,
                  textInputAction: TextInputAction.next,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? l10n.editDlgNameRequired
                      : null,
                ),
                const SizedBox(height: 12),
                TashilTextFormField(
                  key: const Key('edit_delegate_phone_field'),
                  controller: _phoneController,
                  label: l10n.editDlgPhoneLabel,
                  supportingText: l10n.editDlgPhoneHelper,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (v) {
                    final t = v?.trim() ?? '';
                    if (t.isEmpty) return l10n.editDlgPhoneRequired;
                    if (t.length < 10) return l10n.editDlgPhoneIncomplete;
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                _ImageRow(
                  title: l10n.editDlgPersonalPhoto,
                  subtitle: l10n.editDlgPersonalPhotoHint,
                  icon: Icons.person_rounded,
                  bytes: _personalPhotoBytes,
                  existingUrl: _photoUrl,
                  onPick: () => _pick(
                    assign: (f, b) {
                      _personalPhoto = f;
                      _personalPhotoBytes = b;
                    },
                  ),
                  onRemove: () => setState(() {
                    _personalPhoto = null;
                    _personalPhotoBytes = null;
                  }),
                ),
                const SizedBox(height: 12),
                _ImageRow(
                  title: l10n.editDlgIdFront,
                  subtitle: l10n.editDlgIdFrontHint,
                  icon: Icons.badge_outlined,
                  bytes: _idFrontBytes,
                  existingUrl: _frontUrl,
                  onPick: () => _pick(
                    assign: (f, b) {
                      _idFront = f;
                      _idFrontBytes = b;
                    },
                  ),
                  onRemove: () => setState(() {
                    _idFront = null;
                    _idFrontBytes = null;
                  }),
                ),
                const SizedBox(height: 12),
                _ImageRow(
                  title: l10n.editDlgIdBack,
                  subtitle: l10n.editDlgIdBackHint,
                  icon: Icons.flip_rounded,
                  bytes: _idBackBytes,
                  existingUrl: _backUrl,
                  onPick: () => _pick(
                    assign: (f, b) {
                      _idBack = f;
                      _idBackBytes = b;
                    },
                  ),
                  onRemove: () => setState(() {
                    _idBack = null;
                    _idBackBytes = null;
                  }),
                ),
                const SizedBox(height: 20),
                Card(
                  elevation: 0,
                  color: colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.45,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.editDlgIdNumber,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _nationalId.isEmpty
                              ? l10n.editDlgNotAvailable
                              : _nationalId,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.editDlgIdLockedNote,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _saving ? null : _openNationalIdSheet,
                          icon: const Icon(
                            Icons.assignment_turned_in_outlined,
                            size: 18,
                          ),
                          label: Text(l10n.editDlgRequestIdChange),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_rounded),
                    label: Text(
                      _saving ? l10n.editDlgSaving : l10n.saveChanges,
                    ),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      minimumSize: const Size(0, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ImageRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Uint8List? bytes;
  final String existingUrl;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  const _ImageRow({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.bytes,
    required this.existingUrl,
    required this.onPick,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    Widget preview;
    if (bytes != null) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(bytes!, width: 54, height: 54, fit: BoxFit.cover),
      );
    } else if (existingUrl.isNotEmpty) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 54,
          height: 54,
          child: AppPhotoImage(photoUrl: existingUrl, fit: BoxFit.cover),
        ),
      );
    } else {
      preview = Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 28, color: colorScheme.outline),
      );
    }

    return Row(
      children: [
        preview,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: colorScheme.outline),
              ),
            ],
          ),
        ),
        if (bytes != null)
          IconButton(
            icon: Icon(Icons.close_rounded, color: colorScheme.error, size: 20),
            onPressed: onRemove,
            tooltip: AppLocalizations.of(context)!.delete,
          )
        else
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: onPick,
            icon: const Icon(Icons.add_photo_alternate_rounded, size: 16),
            label: Text(
              AppLocalizations.of(context)!.editDlgChoose,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
