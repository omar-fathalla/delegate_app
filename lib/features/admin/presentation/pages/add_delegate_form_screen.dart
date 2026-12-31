import 'package:delegate_app/core/l10n/display_names.dart';
import 'dart:io';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/admin/domain/services/subscription_payment_gateway.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_desktop_layout.dart';
import 'package:delegate_app/features/auth/domain/role_home.dart';
import 'package:delegate_app/features/hr/presentation/hr_shell_nav.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_desktop_sidebar.dart';
import 'package:delegate_app/web/hr_system/hr_shell_link.dart';
import 'package:delegate_app/web/hr_system/hr_web_account_button.dart';
import 'package:delegate_app/web/hr_system/hr_web_header_bridge.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/data/company_chains.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:delegate_app/features/admin/data/chain_duplicate_lookup.dart';
import 'package:delegate_app/features/admin/domain/entities/chain_selection.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_subscription_section.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/features/admin/presentation/utils/storage_intent_failure_text.dart';
import 'package:delegate_app/features/admin/presentation/utils/add_delegate_block_text.dart';

import 'package:url_launcher/url_launcher.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/core/utils/promo_clock_binding.dart';
import 'package:delegate_app/core/widgets/app_snack_bar.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/admin/presentation/pages/delegate_subscription_requests_page.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/features/admin/data/services/company_subscription_terms.dart';
import 'package:delegate_app/features/auth/domain/delegate_login_validator.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_header_height.dart';

class AddDelegateFormScreen extends StatefulWidget {
  final Delegate supervisor;

  /// TAS-1189: the «الشركات العامة» chain the request is sent on
  /// (AddDelegateChains.registrationChain), never the base chain. Null shows
  /// the «could not find the chain» message and blocks sending.
  final CompanyChainOption? registrationChain;

  /// Tests and review screenshots only: replaces the Firestore chain lookup
  /// with fake chains. Production never passes it.
  @visibleForTesting
  final Future<List<Map<String, dynamic>>> Function()? debugOrganizationsLoader;

  /// Tests only: replaces the getCompanySubscriptionTerms call (TAS-727).
  @visibleForTesting
  final Future<bool> Function()? debugFreeChainOnlyLoader;

  /// Tests only: replaces the Firestore duplicate check on send (TAS-963).
  /// May throw [DuplicateChainLookupException] like the real lookup.
  @visibleForTesting
  final Future<DuplicateChainLookup> Function()? debugDuplicateLookup;

  /// True when the page is opened inside the web HR shell with
  /// [pushHrInnerPage] (TAS-140). The shell already shows the side
  /// navigation, the top bar and a breadcrumb, so the page draws only its
  /// form and summary.
  final bool inShell;

  const AddDelegateFormScreen({
    super.key,
    required this.supervisor,
    this.registrationChain,
    this.debugOrganizationsLoader,
    this.debugFreeChainOnlyLoader,
    this.debugDuplicateLookup,
    this.inShell = false,
  });

  @override
  State<AddDelegateFormScreen> createState() => _AddDelegateFormScreenState();
}

class _AddDelegateFormScreenState extends State<AddDelegateFormScreen>
    with WidgetsBindingObserver, PromoClockBinding {
  final _formKey = GlobalKey<FormState>();

  // Text Controllers
  final _firstNameController = TextEditingController();
  final _secondNameController = TextEditingController();
  final _thirdNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _nationalIdController = TextEditingController();
  final _receiptCodeController = TextEditingController();

  // Organizations
  List<Map<String, dynamic>> _organizations = [];
  final Set<String> _selectedOrgUIDs = {};
  Set<String> _duplicateOrgUIDs = {};
  bool _isLoadingOrgs = true;

  // Uploaded Files
  File? _profileImage;
  File? _nationalIdFront;
  File? _nationalIdBack;
  File? _receiptImage;

  // Payment Selection
  SubscriptionPaymentMethod _paymentMethod =
      SubscriptionPaymentMethod.companyDeduction;

  /// TAS-711: the paid method the supervisor picked (from 2027).
  SubscriptionPaymentMethod _paidMethod = SubscriptionPaymentMethod.paymob;

  /// TAS-727: the company is only in free chains, so the delegate is free.
  /// From the server (getCompanySubscriptionTerms); false until it answers.
  bool _freeChainOnly = false;

  /// Sending waits for the answer, so a free company never lands on Paymob
  /// because the supervisor pressed send first (Grok review 2 point 2).
  bool _termsLoaded = false;

  // Receipt code validation state
  bool? _isReceiptCodeValid;

  bool _isSubmitting = false;
  bool _submitSucceeded = false;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _syncPaymentMethod();
    _fetchOrganizations();
    _loadSubscriptionTerms();
  }

  Future<void> _loadSubscriptionTerms() async {
    final loader = widget.debugFreeChainOnlyLoader;
    final freeChainOnly = loader != null
        ? await loader()
        : await CompanySubscriptionTerms().freeChainOnly(_companyUID ?? '');
    if (!mounted) return;
    setState(() {
      _freeChainOnly = freeChainOnly;
      _termsLoaded = true;
      _syncPaymentMethod();
    });
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _secondNameController.dispose();
    _thirdNameController.dispose();
    _phoneController.dispose();
    _nationalIdController.dispose();
    _receiptCodeController.dispose();
    super.dispose();
  }

  /// TAS-254: no chain picker. TAS-1189: the delegate is registered under one
  /// of the company's chains other than the base one; the autoLink functions
  /// link the rest, except the base chain (`baseChainExcluded`).
  Future<void> _fetchOrganizations() async {
    final debugLoader = widget.debugOrganizationsLoader;
    List<Map<String, dynamic>> orgs = const [];
    try {
      if (debugLoader != null) {
        final all = await debugLoader();
        orgs = all.isEmpty ? const [] : [all.first];
      } else {
        final chain = widget.registrationChain;
        if (chain != null) {
          orgs = [
            {'uid': chain.uid, 'name': chain.name},
          ];
        }
      }
    } catch (_) {
      orgs = const [];
    }
    if (!mounted) return;
    setState(() {
      _organizations = orgs;
      _selectedOrgUIDs
        ..clear()
        ..addAll(orgs.map((o) => o['uid'] as String));
      _isLoadingOrgs = false;
    });
  }

  Future<void> _pickImage(void Function(File file) onSelected) async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked != null) {
      setState(() {
        onSelected(File(picked.path));
      });
    }
  }

  void _resetFormAfterSuccessfulSubmit() {
    _formKey.currentState?.reset();
    _firstNameController.clear();
    _secondNameController.clear();
    _thirdNameController.clear();
    _phoneController.clear();
    _nationalIdController.clear();
    _receiptCodeController.clear();
    _selectedOrgUIDs
      ..clear()
      ..addAll(_organizations.map((o) => o['uid'] as String));
    _duplicateOrgUIDs = {};
    _profileImage = null;
    _nationalIdFront = null;
    _nationalIdBack = null;
    _receiptImage = null;
    _isReceiptCodeValid = null;
    _syncPaymentMethod();
  }

  String? get _companyUID => widget.supervisor.companyUID;

  bool get _isFreePromotion =>
      SubscriptionCycleHelper.isFreePromotionActive(null, _companyUID);

  /// Free chain only applies after the free promotion (TAS-727).
  bool get _isFreeChain => !_isFreePromotion && _freeChainOnly;

  /// No payment at all: the free promotion or a free-chain-only company.
  bool get _isFree => _isFreePromotion || _isFreeChain;

  void _syncPaymentMethod() {
    _paymentMethod = _isFreePromotion
        ? SubscriptionPaymentMethod.freePromotion
        : _isFreeChain
        ? SubscriptionPaymentMethod.freeChain
        : _paidMethod;
  }

  bool get _byCompany =>
      _paymentMethod == SubscriptionPaymentMethod.companyDeduction;

  @override
  void onPromoClockTick() {
    if (!mounted) return;
    setState(_syncPaymentMethod);
  }

  Future<void> _submit() async {
    if (_isSubmitting || _submitSucceeded || !_termsLoaded) return;
    if (!_formKey.currentState!.validate()) {
      AppSnackBar.showError(
        context,
        AppLocalizations.of(context)!.adfFixErrors,
      );
      return;
    }

    final chainOptions = _organizations
        .map(
          (o) =>
              ChainOption(uid: o['uid'] as String, name: o['name'] as String),
        )
        .toList();
    if (_selectedOrgUIDs.isEmpty) {
      AppSnackBar.showError(context, _baseChainMissingMessage);
      return;
    }

    late final DuplicateChainLookup lookup;
    try {
      final debugLookup = widget.debugDuplicateLookup;
      lookup = debugLookup != null
          ? await debugLookup()
          : await lookupDuplicateChains(
              firestore: FirebaseFirestore.instance,
              companyUID: widget.supervisor.companyUID,
              nationalId: _nationalIdController.text.trim(),
              phoneNumber: _phoneController.text.trim(),
              organizationUIDs: _selectedOrgUIDs,
            );
    } on DuplicateChainLookupException catch (e) {
      if (!mounted) return;
      // TAS-963: the reason, in the app language (retry only for a failed
      // query; identity conflicts ask to review the ID and phone).
      AppSnackBar.showError(
        context,
        duplicateLookupFailureText(AppLocalizations.of(context)!, e.reason),
      );
      return;
    }
    if (!mounted) return;
    // TAS-700: never a per-delegate «ربط بسلسلة إضافية» request (retired in
    // TAS-254, refused by the rules). A pending request or a delegate already
    // in the company stops here with a clear message (TAS-963: app language).
    final blocked = addDelegateBlockReason(lookup);
    if (blocked != null) {
      setState(() => _duplicateOrgUIDs = lookup.duplicateOrgUids);
      AppSnackBar.showError(
        context,
        addDelegateBlockText(AppLocalizations.of(context)!, blocked),
      );
      return;
    }
    final duplicates = lookup.duplicateOrgUids;
    final selection = partitionSelectedChains(
      all: chainOptions,
      selectedUids: _selectedOrgUIDs,
      duplicateUids: duplicates,
    );
    if (mounted) {
      setState(() => _duplicateOrgUIDs = duplicates);
    }
    // TAS-963: no duplicate-chain warning here. Any duplicate chain comes
    // from a delegate doc or a pending request, which stopped above, and no
    // `max` is passed, so nothing is skipped or dropped at this point
    // (TAS-1058 removed the unused Arabic `warningAr`).
    if (!selection.canSubmit) {
      AppSnackBar.showError(
        context,
        AppLocalizations.of(context)!.adfAlreadyInCompany,
      );
      return;
    }
    final selectedOrgUID = selection.primaryUid!;
    final selectedOrgName = selection.primaryName!;

    if (_profileImage == null) {
      AppSnackBar.showError(
        context,
        AppLocalizations.of(context)!.adfUploadProfilePhoto,
      );
      return;
    }

    if (_nationalIdFront == null || _nationalIdBack == null) {
      AppSnackBar.showError(
        context,
        AppLocalizations.of(context)!.adfUploadIdPhotos,
      );
      return;
    }

    if (_paymentMethod == SubscriptionPaymentMethod.branchReceipt) {
      final code = _receiptCodeController.text.trim();
      if (code.length != 5) {
        AppSnackBar.showError(
          context,
          AppLocalizations.of(context)!.adfReceiptCodeFiveDigits,
        );
        return;
      }
      if (_isReceiptCodeValid == false) {
        AppSnackBar.showError(
          context,
          AppLocalizations.of(context)!.subFailReceiptCodeUsed,
        );
        return;
      }
      if (_receiptImage == null) {
        AppSnackBar.showError(
          context,
          AppLocalizations.of(context)!.adfAttachBranchReceipt,
        );
        return;
      }
    } else if (_paymentMethod == SubscriptionPaymentMethod.instaPay) {
      if (_receiptImage == null) {
        AppSnackBar.showError(
          context,
          AppLocalizations.of(context)!.adfAttachInstaPayReceipt,
        );
        return;
      }
    }

    setState(() => _isSubmitting = true);

    // Hard pre-validation check against duplicate receipt code before uploading files
    if (_paymentMethod == SubscriptionPaymentMethod.branchReceipt) {
      final code = _receiptCodeController.text.trim();
      final repo = sl<DelegateSubscriptionRepository>();
      final checkResult = await repo.isReceiptCodeUsed(
        code,
        companyUID: widget.supervisor.companyUID,
      );
      // TAS-921: a failed check stops here instead of letting the code through.
      if (checkResult.isLeft()) {
        if (!mounted) return;
        setState(() => _isSubmitting = false);
        AppSnackBar.showError(
          context,
          AppLocalizations.of(context)!.subFailReceiptCheckFailed,
        );
        return;
      }
      final isUsed = checkResult.fold((_) => false, (used) => used);
      if (isUsed) {
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _isReceiptCodeValid = false;
        });
        AppSnackBar.showError(
          context,
          AppLocalizations.of(context)!.subFailReceiptCodeUsed,
        );
        return;
      }
    }

    _syncPaymentMethod();
    final remainingMonths = SubscriptionCycleHelper.getRemainingMonthsInCycle();
    final fee = SubscriptionCycleHelper.getProratedSubscriptionFee(
      null,
      _companyUID,
    );

    final repo = sl<DelegateSubscriptionRepository>();
    final result = await repo.submitSubscriptionRequest(
      supervisorUid: widget.supervisor.uid,
      supervisorName: widget.supervisor.fullName,
      supervisorPhone: widget.supervisor.phoneNumber,
      companyUID: widget.supervisor.companyUID,
      companyName: widget.supervisor.companyName,
      organizationUID: selectedOrgUID,
      organizationName: selectedOrgName,
      organizationUIDs: selection.keptUids,
      organizationNames: selection.keptNames,
      skippedDuplicateOrgUIDs: selection.skippedUids,
      baseChainExcluded: true,
      firstName: _firstNameController.text.trim(),
      secondName: _secondNameController.text.trim(),
      thirdName: _thirdNameController.text.trim(),
      phoneNumber: _phoneController.text.trim(),
      nationalId: _nationalIdController.text.trim(),
      profileImage: _profileImage!,
      nationalIdFront: _nationalIdFront!,
      nationalIdBack: _nationalIdBack!,
      paymentMethod: _paymentMethod,
      fee: fee,
      remainingMonths: remainingMonths,
      receiptCode: _paymentMethod == SubscriptionPaymentMethod.branchReceipt
          ? _receiptCodeController.text.trim()
          : null,
      receiptImage:
          (_paymentMethod == SubscriptionPaymentMethod.branchReceipt ||
              _paymentMethod == SubscriptionPaymentMethod.instaPay)
          ? _receiptImage
          : null,
    );

    if (!mounted) return;

    await result.fold(
      (failure) async {
        setState(() => _isSubmitting = false);
        // TAS-903: an upload intent refusal in the app language.
        AppSnackBar.showError(
          context,
          subscriptionFailureText(AppLocalizations.of(context)!, failure),
        );
      },
      (requestId) async {
        final isFree =
            _paymentMethod == SubscriptionPaymentMethod.freePromotion;
        final isFreeChain =
            _paymentMethod == SubscriptionPaymentMethod.freeChain;
        // TAS-711: no checkout; the super admin approves, the company pays.
        final byCompany = _byCompany;
        setState(() {
          _submitSucceeded = true;
          _resetFormAfterSuccessfulSubmit();
        });
        String? checkoutError;
        if (!isFree && !isFreeChain && !byCompany) {
          // Paymob checkout: the server creates the order and computes the amount.
          final checkout = await sl<SubscriptionPaymentGateway>().startCheckout(
            requestId: requestId,
          );
          if (!mounted) return;
          checkout.fold((f) => checkoutError = f.message, (c) {
            launchUrl(c.checkoutUrl, mode: LaunchMode.externalApplication);
          });
          if (!mounted) return;
        }

        if (checkoutError != null) {
          AppSnackBar.showError(context, checkoutError!);
          final goToApprovals = await showTashilDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              title: Row(
                children: [
                  Icon(
                    Icons.error_rounded,
                    color: Theme.of(ctx).colorScheme.error,
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context)!.adfCheckoutFailedTitle,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              content: Text(
                AppLocalizations.of(
                  context,
                )!.adfCheckoutFailedBody(checkoutError!),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(AppLocalizations.of(context)!.adfBackToDelegates),
                ),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.how_to_reg_rounded, size: 18),
                  label: Text(AppLocalizations.of(context)!.adfOpenApprovals),
                ),
              ],
            ),
          );
          if (!mounted) return;
          if (goToApprovals == true) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => DelegateSubscriptionRequestsPage(
                  currentAdmin: widget.supervisor,
                ),
              ),
            );
          } else {
            Navigator.pop(context, true);
          }
          return;
        }

        AppSnackBar.showSuccess(
          context,
          isFree
              ? AppLocalizations.of(context)!.adfSentFreePromotion
              : isFreeChain
              ? AppLocalizations.of(context)!.adfSentFreeChain
              : byCompany
              ? AppLocalizations.of(context)!.adfSentByCompany
              : AppLocalizations.of(context)!.adfSentAwaitingPayment,
        );

        final goToApprovals = await showTashilDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: Theme.of(ctx).colorScheme.primary,
                  size: 26,
                ),
                const SizedBox(width: 10),
                Text(
                  AppLocalizations.of(context)!.adfSentTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            content: Text(
              AppLocalizations.of(context)!.adfSentBody,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(AppLocalizations.of(context)!.adfBackToDelegates),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.how_to_reg_rounded, size: 18),
                label: Text(AppLocalizations.of(context)!.adfOpenApprovals),
              ),
            ],
          ),
        );

        if (!mounted) return;
        if (goToApprovals == true) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => DelegateSubscriptionRequestsPage(
                currentAdmin: widget.supervisor,
              ),
            ),
          );
        } else {
          Navigator.pop(context, true);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final width = MediaQuery.sizeOf(context).width;
    // TAS-925: the direction comes from the app language (it was forced
    // RTL, so the English form was laid out right to left).
    if (widget.inShell) {
      return LayoutBuilder(
        builder: (context, constraints) =>
            _buildShellBody(colorScheme, constraints.maxWidth),
      );
    }
    if (AddDelegateDesktopBreakpoints.useDesktop(
      isWeb: WebRuntimePolicy.isWeb,
      width: width,
    )) {
      return _buildDesktopScaffold(colorScheme, width);
    }

    return _buildFormScaffold(theme, colorScheme);
  }

  Widget _buildFormScaffold(ThemeData theme, ColorScheme colorScheme) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          AppLocalizations.of(context)!.adfTitle,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
      ),
      body: _isLoadingOrgs
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              // TAS-960: the submit button ends the page, with no FAB or
              // navigation bar under it; a snackbar that stays (TAS-593)
              // would cover it without the clearance.
              child: SnackBarClearance(
                builder: (context, clearance) => SingleChildScrollView(
                  key: const ValueKey('add_delegate_mobile_scroll'),
                  padding: EdgeInsetsDirectional.fromSTEB(
                    16,
                    12,
                    16,
                    12 + clearance,
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Subscription Cycle Info Card
                        _buildCycleBanner(colorScheme),
                        const SizedBox(height: 16),

                        // 2. Select Organization Section
                        _buildOrganizationSelector(colorScheme),
                        const SizedBox(height: 16),

                        // 3. Personal Information
                        _buildSectionHeader(
                          AppLocalizations.of(context)!.adfPersonalSection,
                          Icons.badge_rounded,
                        ),
                        const SizedBox(height: 8),
                        _buildPersonalInfoCard(colorScheme),
                        const SizedBox(height: 16),

                        // 4. Documents & Photos Upload
                        _buildSectionHeader(
                          AppLocalizations.of(context)!.adfDocumentsSection,
                          Icons.upload_file_rounded,
                        ),
                        const SizedBox(height: 8),
                        _buildDocumentsCard(colorScheme),
                        const SizedBox(height: 16),

                        // 5. Payment Method & Subscription
                        _buildSectionHeader(
                          _isFreePromotion
                              ? AppLocalizations.of(
                                  context,
                                )!.adfPromoSectionTitle(
                                  SubscriptionCycleHelper.freePromotionLastDayShort(),
                                )
                              : _isFreeChain
                              ? AppLocalizations.of(
                                  context,
                                )!.adfFreeChainSectionTitle
                              : _paidSectionTitle,
                          _isFree
                              ? Icons.card_giftcard_rounded
                              : Symbols.payments_rounded,
                        ),
                        const SizedBox(height: 8),
                        _isFreePromotion
                            ? _buildFreePromotionCard(colorScheme)
                            : _isFreeChain
                            ? const AddDelegateFreeChainCard()
                            : _buildPaymobCard(colorScheme),
                        const SizedBox(height: 24),

                        // 6. Submit Button
                        AddDelegateSubmitButton(
                          isFree: _isFree,
                          isBusy: _isSubmitting || _submitSucceeded,
                          onSubmit: _termsLoaded ? _submit : null,
                        ),
                        const SizedBox(height: 48),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildCycleBanner(ColorScheme colorScheme) {
    return AddDelegateCycleBanner(
      isFree: _isFreePromotion,
      colorScheme: colorScheme,
    );
  }

  String get _baseChainMissingMessage =>
      AppLocalizations.of(context)!.adfBaseChainMissing;

  /// «الاشتراك والدفع (N أشهر - X ج.م)», one key with placeholders (TAS-925).
  String get _paidSectionTitle =>
      AppLocalizations.of(context)!.adfPaidSectionTitle(
        '${SubscriptionCycleHelper.getRemainingMonthsInCycle()}',
        SubscriptionCycleHelper.formatEgp(
          SubscriptionCycleHelper.getProratedSubscriptionFee(null, _companyUID),
        ),
      );

  /// TAS-254: replaces the chain picker: the chain the request is sent on.
  Widget _buildOrganizationSelector(ColorScheme colorScheme) {
    final base = _organizations.isEmpty
        ? null
        : _organizations.first['name']?.toString();
    final missing = !_isLoadingOrgs && base == null;
    return Container(
      key: const ValueKey('add_delegate_base_chain_note'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: missing
            ? colorScheme.errorContainer
            : colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            missing ? Icons.error_outline_rounded : Icons.hub_rounded,
            color: missing ? colorScheme.onErrorContainer : colorScheme.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _isLoadingOrgs
                  ? AppLocalizations.of(context)!.adfLoadingCompany
                  : missing
                  ? _baseChainMissingMessage
                  : AppLocalizations.of(context)!.adfBaseChainNote(
                      localizeChainName(base!, AppLocalizations.of(context)),
                    ),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: missing
                    ? colorScheme.onErrorContainer
                    : colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        // TAS-924: wraps instead of overflowing with a large font.
        Expanded(
          child: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  // TAS-640: the fields come from the design kit (C-08), so they look like
  // every other form and still take part in `_formKey.validate()`.
  Widget _buildNameField(
    TextEditingController controller,
    String label, {
    Key? key,
  }) {
    return TashilTextFormField(
      key: key,
      controller: controller,
      label: label,
      isRequired: true,
      textInputAction: TextInputAction.next,
      validator: (v) => (v == null || v.trim().isEmpty)
          ? AppLocalizations.of(context)!.prsRequired
          : null,
    );
  }

  Widget _buildPhoneField() {
    return TashilTextFormField(
      key: const Key('add_delegate_phone_field'),
      controller: _phoneController,
      // TAS-924: a short label that is never cut at 200% text; «for login»
      // moves to the supporting text, same meaning.
      label: AppLocalizations.of(context)!.adfPhoneLabel,
      isRequired: true,
      supportingText: AppLocalizations.of(context)!.adfPhoneSupporting,
      keyboardType: TextInputType.phone,
      textDirection: TextDirection.ltr,
      textInputAction: TextInputAction.next,
      leadingIcon: Icons.phone_android_rounded,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      validator: (v) {
        if (v == null || v.trim().isEmpty)
          return AppLocalizations.of(context)!.adfEnterPhone;
        if (!RegExp(r'^01[0125][0-9]{8}$').hasMatch(v.trim())) {
          return AppLocalizations.of(context)!.adfInvalidPhone;
        }
        return null;
      },
    );
  }

  Widget _buildNationalIdField() {
    return TashilTextFormField(
      key: const Key('add_delegate_national_id_field'),
      controller: _nationalIdController,
      // TAS-640 (Grok note 5): a short label that is never cut at 200% text;
      // the 14 / 15 digits and the default-password note move to the
      // supporting text, same meaning.
      // TAS-924: shorter still, it was cut at 200% on a 411dp phone.
      label: AppLocalizations.of(context)!.adfNationalIdLabel,
      isRequired: true,
      supportingText: AppLocalizations.of(context)!.adfNationalIdSupporting,
      keyboardType: TextInputType.number,
      textDirection: TextDirection.ltr,
      leadingIcon: Symbols.credit_card_rounded,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(delegateIdMaxDigits),
      ],
      validator: (v) {
        if (v == null || v.trim().isEmpty)
          return AppLocalizations.of(context)!.adfEnterNationalId;
        if (!isValidDelegateId(v)) {
          return AppLocalizations.of(context)!.adfInvalidNationalId;
        }
        if (!isPlausibleNewDelegateId(v)) {
          return AppLocalizations.of(context)!.adfImpossibleNationalId;
        }
        return null;
      },
    );
  }

  /// Name, father's name and family name side by side, then phone and ID.
  ///
  /// TAS-924: the names go one under the other when the system font is
  /// large (130% or more) or when a third of the width cannot hold the longest
  /// name label (the kit label is one line and must never be cut).
  List<Widget> _personalFields() => [
    const RequiredFieldsNote(),
    LayoutBuilder(
      builder: (context, constraints) {
        final l10n = AppLocalizations.of(context)!;
        final labels = [
          l10n.adfFirstName,
          l10n.adfFatherName,
          l10n.adfFamilyName,
        ];
        final names = [
          _buildNameField(
            _firstNameController,
            labels[0],
            key: const Key('add_delegate_first_name_field'),
          ),
          _buildNameField(
            _secondNameController,
            labels[1],
            key: const Key('add_delegate_second_name_field'),
          ),
          _buildNameField(
            _thirdNameController,
            labels[2],
            key: const Key('add_delegate_third_name_field'),
          ),
        ];
        final scaler = MediaQuery.textScalerOf(context);
        // The style the outlined field draws its resting label with.
        final theme = Theme.of(context);
        final style = theme.textTheme.bodyLarge?.merge(
          theme.inputDecorationTheme.labelStyle,
        );
        var widestLabel = 0.0;
        for (final label in labels) {
          final painter = TextPainter(
            text: TextSpan(text: '$label *', style: style),
            textDirection: Directionality.of(context),
            locale: Localizations.localeOf(context),
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          if (painter.width > widestLabel) widestLabel = painter.width;
          painter.dispose();
        }
        // The outlined field's start and end padding around its label, plus
        // the 48dp error icon the kit field shows after a failed validate.
        const fieldChrome = 2 * TashilSpacing.lg + TashilSpacing.sm + 48;
        final perField = (constraints.maxWidth - 2 * TashilSpacing.sm) / 3;
        final stacked =
            scaler.scale(1) >= 1.3 || perField < widestLabel + fieldChrome;
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              names[0],
              const SizedBox(height: TashilSpacing.lg),
              names[1],
              const SizedBox(height: TashilSpacing.lg),
              names[2],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: names[0]),
            const SizedBox(width: TashilSpacing.sm),
            Expanded(child: names[1]),
            const SizedBox(width: TashilSpacing.sm),
            Expanded(child: names[2]),
          ],
        );
      },
    ),
    _buildPhoneField(),
    _buildNationalIdField(),
  ];

  Widget _buildPersonalInfoCard(ColorScheme colorScheme) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: FormColumn(gap: TashilSpacing.md, children: _personalFields()),
      ),
    );
  }

  Widget _buildDocumentsCard(ColorScheme colorScheme) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            _buildImagePickerTile(
              title: AppLocalizations.of(context)!.adfProfilePhotoTitle,
              subtitle: AppLocalizations.of(context)!.adfProfilePhotoHint,
              icon: Icons.account_circle_rounded,
              file: _profileImage,
              onPick: () => _pickImage((f) => _profileImage = f),
              actionKey: const ValueKey('add_delegate_pick_profile'),
              onRemove: () => setState(() => _profileImage = null),
            ),
            const Divider(height: 20),
            _buildImagePickerTile(
              title: AppLocalizations.of(context)!.adfIdFrontTitle,
              subtitle: AppLocalizations.of(context)!.adfIdFrontHint,
              icon: Icons.featured_play_list_rounded,
              file: _nationalIdFront,
              onPick: () => _pickImage((f) => _nationalIdFront = f),
              actionKey: const ValueKey('add_delegate_pick_id_front'),
              onRemove: () => setState(() => _nationalIdFront = null),
            ),
            const Divider(height: 20),
            _buildImagePickerTile(
              title: AppLocalizations.of(context)!.adfIdBackTitle,
              subtitle: AppLocalizations.of(context)!.adfIdBackHint,
              icon: Icons.flip_rounded,
              file: _nationalIdBack,
              onPick: () => _pickImage((f) => _nationalIdBack = f),
              actionKey: const ValueKey('add_delegate_pick_id_back'),
              onRemove: () => setState(() => _nationalIdBack = null),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePickerTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required File? file,
    required VoidCallback onPick,
    required VoidCallback onRemove,
    Key? actionKey,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    // TAS-977: with a large font (same switch as the name fields, TAS-924) the
    // button goes under the text, so long words keep the whole row width and
    // are not broken in the middle («Delegate' / s»). Same pattern as TAS-811.
    final stacked = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    final Widget action = file != null
        ? IconButton(
            key: actionKey,
            icon: Icon(Icons.close_rounded, color: colorScheme.error, size: 20),
            onPressed: onRemove,
            tooltip: AppLocalizations.of(context)!.delete,
          )
        : OutlinedButton.icon(
            key: actionKey,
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
          );
    final content = Row(
      children: [
        if (file != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.file(file, width: 54, height: 54, fit: BoxFit.cover),
          )
        else
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 28, color: colorScheme.outline),
          ),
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
        if (!stacked) action,
      ],
    );
    if (!stacked) return content;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        content,
        const SizedBox(height: 8),
        Align(alignment: AlignmentDirectional.centerEnd, child: action),
      ],
    );
  }

  /// كارت الدفع الإلكتروني عبر Paymob بعد انتهاء العرض الترويجي.
  Widget _buildPaymobCard(ColorScheme colorScheme) {
    return AddDelegatePaymobCard(
      companyUID: _companyUID,
      colorScheme: colorScheme,
      method: _paidMethod,
      onMethodChanged: (m) => setState(() {
        _paidMethod = m;
        _syncPaymentMethod();
      }),
    );
  }

  Widget _buildFreePromotionCard(ColorScheme colorScheme) {
    return AddDelegateFreePromotionCard(colorScheme: colorScheme);
  }

  // ───────────────────── Desktop web (MD3 Model 1) ─────────────────────

  /// null = follow the window width; set when the user toggles the nav.
  bool? _navExpandedOverride;

  bool get _usesHrShell =>
      usesWebHrSystem(widget.supervisor.role, isWeb: WebRuntimePolicy.isWeb);

  List<ChainOption> get _chainOptions => _organizations
      .map(
        (o) => ChainOption(uid: o['uid'] as String, name: o['name'] as String),
      )
      .toList();

  ImageProvider? _previewOf(File? file) {
    if (file == null) return null;
    // image_picker hands back a blob: URL on the web.
    return kIsWeb ? NetworkImage(file.path) : FileImage(file);
  }

  /// Leaves this page for a destination of the HR shell underneath.
  void _leaveTo(void Function() action) {
    Navigator.of(context).maybePop();
    action();
  }

  Widget _buildDesktopScaffold(ColorScheme colorScheme, double width) {
    final twoColumns = width >= AddDelegateDesktopBreakpoints.twoColumns;
    final navExpanded =
        _navExpandedOverride ??
        (width >= AddDelegateDesktopBreakpoints.expandedNav);
    final content = Column(
      children: [
        _buildDesktopHeader(colorScheme),
        Expanded(
          child: _isLoadingOrgs
              ? const Center(child: CircularProgressIndicator())
              : Form(
                  key: _formKey,
                  child: twoColumns
                      ? _buildTwoColumnBody(colorScheme, width)
                      : _buildSingleColumnBody(colorScheme),
                ),
        ),
      ],
    );
    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      body: Row(
        children: [
          if (_usesHrShell)
            HRDesktopSidebar(
              delegate: widget.supervisor,
              selectedIndex: kHrTabDelegates,
              isExpanded: navExpanded,
              onToggleExpanded: () =>
                  setState(() => _navExpandedOverride = !navExpanded),
              onItemSelected: (index) {
                if (index == kHrTabDelegates) {
                  Navigator.of(context).maybePop();
                  return;
                }
                _leaveTo(() => HrShellLink.selectTab(index));
              },
              onOpenProfile: () =>
                  _leaveTo(() => HrShellLink.selectMenu('profile')),
              onOpenSettings: () =>
                  _leaveTo(() => HrShellLink.selectMenu('settings')),
              onLogout: () => _leaveTo(() => HrShellLink.selectMenu('logout')),
            ),
          Expanded(child: content),
        ],
      ),
    );
  }

  /// The page inside the web HR shell: no sidebar and no header of its own.
  Widget _buildShellBody(ColorScheme colorScheme, double width) {
    if (_isLoadingOrgs) {
      return const Center(child: CircularProgressIndicator());
    }
    return Form(
      key: _formKey,
      child: width >= AddDelegateDesktopBreakpoints.twoColumnsInShell
          ? _buildTwoColumnBody(colorScheme, width)
          : _buildSingleColumnBody(colorScheme),
    );
  }

  Widget _buildDesktopHeader(ColorScheme colorScheme) {
    final l10n = AppLocalizations.of(context);
    final bridge = HrShellLink.bridge;
    return Container(
      height: hrHeaderHeight(context), // TAS-949: grows with the font
      padding: const EdgeInsetsDirectional.only(start: 8, end: 20),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('add_delegate_back'),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // TAS-949 note 5: the breadcrumb shrinks instead of
                    // overflowing sideways with a large font.
                    Flexible(
                      child: Text(
                        AppLocalizations.of(context)!.hrShellDelegatesTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Icon(
                      // Points to the next crumb in both directions.
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.chevron_left_rounded
                          : Icons.chevron_right_rounded,
                      size: 16,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    Flexible(
                      child: Text(
                        l10n!.addDelegate,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  AppLocalizations.of(context)!.adfTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          if (bridge != null)
            ListenableBuilder(
              listenable: bridge,
              builder: (context, _) => HrWebHeaderBell(
                unread: bridge.unread,
                onPressed: bridge.openNotifications == null
                    ? null
                    : () => _leaveTo(HrShellLink.openNotifications),
              ),
            ),
          if (_usesHrShell) ...[
            const SizedBox(width: 10),
            HrWebAccountButton(delegate: widget.supervisor, showName: false),
          ],
        ],
      ),
    );
  }

  /// Form sections as stacked cards (chains, personal data, images, plan).
  List<Widget> _buildDesktopFormCards(ColorScheme colorScheme) {
    return [
      _buildOrganizationSelector(colorScheme),
      const SizedBox(height: 16),
      AddDelegateSectionCard(
        icon: Icons.badge_rounded,
        title: AppLocalizations.of(context)!.adfPersonalSection,
        // TAS-640: `FormColumn` keeps the fields at 560dp inside the
        // desktop column; the column split itself is unchanged.
        child: FormColumn(children: _personalFields()),
      ),
      const SizedBox(height: 16),
      AddDelegateSectionCard(
        icon: Icons.upload_file_rounded,
        title: AppLocalizations.of(context)!.adfDocumentsSection,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AddDelegateImageSlot(
                key: const ValueKey('add_delegate_slot_profile'),
                title: AppLocalizations.of(context)!.adfProfilePhotoTitle,
                subtitle: AppLocalizations.of(context)!.adfProfilePhotoHint,
                icon: Icons.account_circle_rounded,
                image: _previewOf(_profileImage),
                onPick: () => _pickImage((f) => _profileImage = f),
                onRemove: () => setState(() => _profileImage = null),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AddDelegateImageSlot(
                key: const ValueKey('add_delegate_slot_id_front'),
                title: AppLocalizations.of(context)!.adfIdFrontTitle,
                subtitle: AppLocalizations.of(context)!.adfIdFrontHint,
                icon: Icons.featured_play_list_rounded,
                image: _previewOf(_nationalIdFront),
                onPick: () => _pickImage((f) => _nationalIdFront = f),
                onRemove: () => setState(() => _nationalIdFront = null),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AddDelegateImageSlot(
                key: const ValueKey('add_delegate_slot_id_back'),
                title: AppLocalizations.of(context)!.adfIdBackTitle,
                subtitle: AppLocalizations.of(context)!.adfIdBackHint,
                icon: Icons.flip_rounded,
                image: _previewOf(_nationalIdBack),
                onPick: () => _pickImage((f) => _nationalIdBack = f),
                onRemove: () => setState(() => _nationalIdBack = null),
              ),
            ),
          ],
        ),
      ),
      // The free offer is announced once, by the cycle banner (in the
      // summary column when there are two columns). Only a paid plan needs
      // its own section here (TAS-140).
      if (_isFreeChain) ...[
        const SizedBox(height: 16),
        const AddDelegateFreeChainCard(),
      ] else if (!_isFreePromotion) ...[
        const SizedBox(height: 16),
        AddDelegateSectionCard(
          key: const ValueKey('add_delegate_payment_section'),
          icon: Symbols.payments_rounded,
          title: _paidSectionTitle,
          child: _buildPaymobCard(colorScheme),
        ),
      ],
    ];
  }

  Widget _buildTwoColumnBody(ColorScheme colorScheme, double width) {
    final summaryWidth = width >= AddDelegateDesktopBreakpoints.expandedNav
        ? 360.0
        : 320.0;
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SingleChildScrollView(
                key: const ValueKey('add_delegate_form_scroll'),
                padding: const EdgeInsetsDirectional.fromSTEB(24, 20, 12, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _buildDesktopFormCards(colorScheme),
                ),
              ),
            ),
            SizedBox(
              width: summaryWidth,
              // TAS-960: the summary ends with the submit button.
              child: SnackBarClearance(
                builder: (context, clearance) => SingleChildScrollView(
                  key: const ValueKey('add_delegate_summary_scroll'),
                  padding: EdgeInsetsDirectional.fromSTEB(
                    12,
                    20,
                    24,
                    32 + clearance,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildCycleBanner(colorScheme),
                      const SizedBox(height: 16),
                      _buildSummaryPanel(colorScheme),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSingleColumnBody(ColorScheme colorScheme) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey('add_delegate_form_scroll'),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 840),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildCycleBanner(colorScheme),
                    const SizedBox(height: 16),
                    ..._buildDesktopFormCards(colorScheme),
                  ],
                ),
              ),
            ),
          ),
        ),
        Material(
          key: const ValueKey('add_delegate_bottom_bar'),
          color: colorScheme.surfaceContainer,
          elevation: 3,
          shadowColor: Theme.of(context).colorScheme.shadow,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  const Spacer(),
                  SizedBox(
                    width: 340,
                    child: AddDelegateSubmitButton(
                      isFree: _isFree,
                      isBusy: _isSubmitting || _submitSucceeded,
                      onSubmit: _termsLoaded ? _submit : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryPanel(ColorScheme colorScheme) {
    final selection = partitionSelectedChains(
      all: _chainOptions,
      selectedUids: _selectedOrgUIDs,
      duplicateUids: _duplicateOrgUIDs,
    );
    final images = [
      _profileImage,
      _nationalIdFront,
      _nationalIdBack,
    ].where((f) => f != null).length;
    final fee = SubscriptionCycleHelper.getProratedSubscriptionFee(
      null,
      _companyUID,
    );
    return Card(
      key: const ValueKey('add_delegate_summary'),
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: ListenableBuilder(
          listenable: Listenable.merge([
            _firstNameController,
            _secondNameController,
            _thirdNameController,
            _phoneController,
          ]),
          builder: (context, _) {
            final name = [
              _firstNameController.text.trim(),
              _secondNameController.text.trim(),
              _thirdNameController.text.trim(),
            ].where((p) => p.isNotEmpty).join(' ');
            final phone = _phoneController.text.trim();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AppLocalizations.of(context)!.adfSummaryTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                AddDelegateSummaryLine(
                  label: AppLocalizations.of(context)!.adfBaseChain,
                  value: selection.kept.isEmpty
                      ? '—'
                      : localizeChainName(
                          selection.kept.first.name,
                          AppLocalizations.of(context),
                        ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppLocalizations.of(context)!.adfLinkedAfterApproval,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const Divider(height: 20),
                AddDelegateSummaryLine(
                  label: AppLocalizations.of(context)!.adfSummaryDelegate,
                  value: name.isEmpty ? '—' : name,
                ),
                AddDelegateSummaryLine(
                  label: AppLocalizations.of(context)!.phoneNumber,
                  value: phone.isEmpty ? '—' : phone,
                  ltrValue: phone.isNotEmpty,
                ),
                AddDelegateSummaryLine(
                  label: AppLocalizations.of(context)!.adfSummaryPhotos,
                  value: AppLocalizations.of(
                    context,
                  )!.adfPhotosCount(images, 3),
                ),
                const Divider(height: 20),
                AddDelegateSummaryLine(
                  label: AppLocalizations.of(context)!.adfSubscriptionCost,
                  value: _isFree
                      ? AppLocalizations.of(context)!.adfFreeZero
                      : AppLocalizations.of(
                          context,
                        )!.amountEgp(SubscriptionCycleHelper.formatEgp(fee)),
                  emphasize: true,
                ),
                const SizedBox(height: 16),
                AddDelegateSubmitButton(
                  isFree: _isFree,
                  isBusy: _isSubmitting || _submitSucceeded,
                  onSubmit: _termsLoaded ? _submit : null,
                ),
                const SizedBox(height: 8),
                TextButton(
                  key: const ValueKey('add_delegate_cancel'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: _isSubmitting
                      ? null
                      : () => Navigator.of(context).maybePop(),
                  child: Text(AppLocalizations.of(context)!.cancel),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
