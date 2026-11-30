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
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:delegate_app/features/admin/data/base_chain.dart';
import 'package:delegate_app/features/admin/data/chain_duplicate_lookup.dart';
import 'package:delegate_app/features/admin/domain/entities/chain_selection.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_subscription_section.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

import 'package:url_launcher/url_launcher.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/core/utils/promo_clock_binding.dart';
import 'package:delegate_app/core/widgets/app_snack_bar.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/admin/presentation/pages/delegate_subscription_requests_page.dart';
import 'package:delegate_app/injection_container.dart';

class AddDelegateFormScreen extends StatefulWidget {
  final Delegate supervisor;

  /// Tests and review screenshots only: replaces the Firestore chain lookup
  /// with fake chains. Production never passes it.
  @visibleForTesting
  final Future<List<Map<String, dynamic>>> Function()? debugOrganizationsLoader;

  /// True when the page is opened inside the web HR shell with
  /// [pushHrInnerPage] (TAS-140). The shell already shows the side
  /// navigation, the top bar and a breadcrumb, so the page draws only its
  /// form and summary.
  final bool inShell;

  const AddDelegateFormScreen({
    super.key,
    required this.supervisor,
    this.debugOrganizationsLoader,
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

  /// TAS-254: no chain picker. Every new delegate is registered under the
  /// base (free) chain of the company; the autoLink functions link the
  /// delegate to every other chain the company has joined.
  Future<void> _fetchOrganizations() async {
    final debugLoader = widget.debugOrganizationsLoader;
    List<Map<String, dynamic>> orgs = const [];
    try {
      if (debugLoader != null) {
        final all = await debugLoader();
        orgs = all.isEmpty ? const [] : [all.first];
      } else {
        final base = await loadBaseChain(FirebaseFirestore.instance);
        if (base != null)
          orgs = [
            {'uid': base.uid, 'name': base.name},
          ];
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

  void _syncPaymentMethod() {
    _paymentMethod = _isFreePromotion
        ? SubscriptionPaymentMethod.freePromotion
        : SubscriptionPaymentMethod.paymob;
  }

  @override
  void onPromoClockTick() {
    if (!mounted) return;
    setState(_syncPaymentMethod);
  }

  Future<void> _submit() async {
    if (_isSubmitting || _submitSucceeded) return;
    if (!_formKey.currentState!.validate()) {
      AppSnackBar.showError(
        context,
        'يرجى استكمال البيانات المطلوبة وتصحيح الأخطاء.',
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
      lookup = await lookupDuplicateChains(
        firestore: FirebaseFirestore.instance,
        companyUID: widget.supervisor.companyUID,
        nationalId: _nationalIdController.text.trim(),
        phoneNumber: _phoneController.text.trim(),
        organizationUIDs: _selectedOrgUIDs,
      );
    } on DuplicateChainLookupException catch (e) {
      AppSnackBar.showError(context, e.message);
      return;
    }
    if (!mounted) return;
    final duplicates = lookup.duplicateOrgUids;
    final selection = partitionSelectedChains(
      all: chainOptions,
      selectedUids: _selectedOrgUIDs,
      duplicateUids: duplicates,
    );
    if (mounted) {
      setState(() => _duplicateOrgUIDs = duplicates);
    }
    if (selection.warningAr != null && mounted) {
      if (!selection.canSubmit) {
        AppSnackBar.showError(context, selection.warningAr!);
        return;
      }
      AppSnackBar.showInfo(context, selection.warningAr!);
    }
    if (!selection.canSubmit) {
      AppSnackBar.showError(context, 'المندوب ده متسجل بالفعل في الشركة.');
      return;
    }
    final selectedOrgUID = selection.primaryUid!;
    final selectedOrgName = selection.primaryName!;

    // Partial duplicate: attach remaining chains to the existing uid, no new fee.
    if (selection.skippedUids.isNotEmpty &&
        lookup.existingDelegateUid != null &&
        lookup.existingDelegateUid!.trim().isNotEmpty &&
        selection.keptUids.isNotEmpty) {
      setState(() => _isSubmitting = true);
      final repo = sl<DelegateSubscriptionRepository>();
      final existing = await repo.loadCompanyDelegate(
        companyUID: widget.supervisor.companyUID,
        organizationUID:
            lookup.existingDelegateOrganizationUID ??
            selection.skippedUids.first,
        uid: lookup.existingDelegateUid!,
      );
      if (!mounted) return;
      final loaded = existing.fold<Delegate?>((f) {
        setState(() => _isSubmitting = false);
        AppSnackBar.showError(context, f.message);
        return null;
      }, (d) => d);
      if (loaded == null) return;
      final result = await repo.submitAddOrganizationRequest(
        supervisorUid: widget.supervisor.uid,
        supervisorName: widget.supervisor.fullName,
        supervisorPhone: widget.supervisor.phoneNumber,
        companyUID: widget.supervisor.companyUID,
        companyName: widget.supervisor.companyName,
        targetOrganizationUID: selectedOrgUID,
        targetOrganizationName: selectedOrgName,
        organizationUIDs: selection.keptUids,
        organizationNames: selection.keptNames,
        existingDelegate: loaded,
        paymentMethod: SubscriptionPaymentMethod.notRequired,
      );
      if (!mounted) return;
      await result.fold(
        (failure) async {
          setState(() => _isSubmitting = false);
          AppSnackBar.showError(context, failure.message);
        },
        (requestId) async {
          setState(() {
            _submitSucceeded = true;
            _resetFormAfterSuccessfulSubmit();
          });
          AppSnackBar.showSuccess(
            context,
            'تم إرسال طلب ربط المندوب الحالي بالسلاسل المتبقية بدون رسوم إضافية. بانتظار اعتماد الإدارة.',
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
                    'تم إرسال الطلب بنجاح',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              content: const Text(
                'سيتم ربط المندوب الحالي بالسلاسل المتبقية بدون إنشاء هوية أو رسم جديد.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('حسناً'),
                ),
              ],
            ),
          );
          if (!mounted) return;
          if (goToApprovals == true) {
            // left for consistency with the new-delegate path; default is just close.
          }
          if (mounted) Navigator.of(context).pop();
        },
      );
      return;
    }
    if (_profileImage == null) {
      AppSnackBar.showError(context, 'يرجى رفع الصورة الشخصية للمندوب.');
      return;
    }

    if (_nationalIdFront == null || _nationalIdBack == null) {
      AppSnackBar.showError(
        context,
        'يرجى رفع صورة بطاقة الرقم القومي (الوجه والظهر).',
      );
      return;
    }

    if (_paymentMethod == SubscriptionPaymentMethod.branchReceipt) {
      final code = _receiptCodeController.text.trim();
      if (code.length != 5) {
        AppSnackBar.showError(
          context,
          'كود الإيصال الإلكتروني يجب أن يتكون من 5 أرقام بالضبط.',
        );
        return;
      }
      if (_isReceiptCodeValid == false) {
        AppSnackBar.showError(
          context,
          'كود الإيصال الخماسي ($code) مستخدم مسبقاً في النظام، يرجى إدخال كود صالح.',
        );
        return;
      }
      if (_receiptImage == null) {
        AppSnackBar.showError(
          context,
          'يرجى إرفاق صورة الإيصال الإلكتروني من تسويق الفرع.',
        );
        return;
      }
    } else if (_paymentMethod == SubscriptionPaymentMethod.instaPay) {
      if (_receiptImage == null) {
        AppSnackBar.showError(
          context,
          'يرجى إرفاق صورة إيصال التحويل أو إشعار الدفع من تطبيق انستاباي.',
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
      final isUsed = checkResult.fold((_) => false, (used) => used);
      if (isUsed) {
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _isReceiptCodeValid = false;
        });
        AppSnackBar.showError(
          context,
          'كود الإيصال الخماسي ($code) مستخدم مسبقاً في النظام ولا يمكن تكراره.',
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
        AppSnackBar.showError(context, failure.message);
      },
      (requestId) async {
        final isFree =
            _paymentMethod == SubscriptionPaymentMethod.freePromotion;
        setState(() {
          _submitSucceeded = true;
          _resetFormAfterSuccessfulSubmit();
        });
        String? checkoutError;
        if (!isFree) {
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
                      'تعذر بدء الدفع الإلكتروني',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              content: Text(
                '$checkoutError\n\nتم حفظ طلب التسجيل، لكن لم يبدأ الدفع. يمكنك إعادة المحاولة من شاشة الاعتمادات.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('العودة للمناديب'),
                ),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.how_to_reg_rounded, size: 18),
                  label: const Text('عرض شاشة الاعتمادات'),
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
              ? 'تم إرسال طلب تسجيل المندوب بنجاح (مجاناً ضمن العرض الترويجي)! بانتظار اعتماد الإدارة.'
              : 'تم إرسال طلب التسجيل بانتظار الدفع الإلكتروني، ثم اعتماد الدعم الفني.',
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
                  'تم إرسال الطلب بنجاح',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            content: Text(
              'تم إرسال طلب تسجيل المندوب بنجاح! يمكنك الآن متابعة حالة اعتماد المندوب (قيد الانتظار / تم الاعتماد / مرفوض) من شاشة الاعتمادات.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('العودة للمناديب'),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.how_to_reg_rounded, size: 18),
                label: const Text('عرض شاشة الاعتمادات'),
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
    if (widget.inShell) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: LayoutBuilder(
          builder: (context, constraints) =>
              _buildShellBody(colorScheme, constraints.maxWidth),
        ),
      );
    }
    if (AddDelegateDesktopBreakpoints.useDesktop(
      isWeb: WebRuntimePolicy.isWeb,
      width: width,
    )) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: _buildDesktopScaffold(colorScheme, width),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: _buildFormScaffold(theme, colorScheme),
    );
  }

  Widget _buildFormScaffold(ThemeData theme, ColorScheme colorScheme) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          'إضافة مندوب لمنظمة جديدة',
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
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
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
                        'البيانات الشخصية للمندوب',
                        Icons.badge_rounded,
                      ),
                      const SizedBox(height: 8),
                      _buildPersonalInfoCard(colorScheme),
                      const SizedBox(height: 16),

                      // 4. Documents & Photos Upload
                      _buildSectionHeader(
                        'المستندات والصور المرفقة',
                        Icons.upload_file_rounded,
                      ),
                      const SizedBox(height: 8),
                      _buildDocumentsCard(colorScheme),
                      const SizedBox(height: 16),

                      // 5. Payment Method & Subscription
                      _buildSectionHeader(
                        _isFreePromotion
                            ? 'الاشتراك والربط (مجاناً حتى 31/12)'
                            : 'الاشتراك والدفع الإلكتروني (${SubscriptionCycleHelper.getRemainingMonthsInCycle()} أشهر - ${SubscriptionCycleHelper.formatEgp(SubscriptionCycleHelper.getProratedSubscriptionFee(null, _companyUID))} ج.م)',
                        _isFreePromotion
                            ? Icons.card_giftcard_rounded
                            : Symbols.payments_rounded,
                      ),
                      const SizedBox(height: 8),
                      _isFreePromotion
                          ? _buildFreePromotionCard(colorScheme)
                          : _buildPaymobCard(colorScheme),
                      const SizedBox(height: 24),

                      // 6. Submit Button
                      AddDelegateSubmitButton(
                        isFree: _isFreePromotion,
                        isBusy: _isSubmitting || _submitSucceeded,
                        onSubmit: _submit,
                      ),
                      const SizedBox(height: 48),
                    ],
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
      'تعذر تحديد السلسلة الأساسية للمندوب. حاول مرة تانية أو كلم الدعم الفني.';

  /// TAS-254: replaces the chain picker. The delegate is registered under the
  /// base chain and linked to every company chain automatically.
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
                  ? 'جاري تحميل بيانات الشركة...'
                  : missing
                  ? _baseChainMissingMessage
                  : 'المندوب هيتسجل في الشركة على $base، وبعد الاعتماد بيتربط تلقائياً بكل السلاسل المضافة للشركة. لإضافة سلسلة جديدة استخدم «إضافة سلاسل للشركة».',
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
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  InputDecoration _buildM3InputDecoration({
    required BuildContext context,
    required String labelText,
    String? hintText,
    String? helperText,
    Widget? prefixIcon,
    Widget? suffixIcon,
    EdgeInsetsGeometry? contentPadding,
    bool desktop = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      helperText: helperText,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: colorScheme.surfaceContainerLowest,
      labelStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.normal,
        color: colorScheme.onSurfaceVariant,
      ),
      floatingLabelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
        color: colorScheme.primary,
      ),
      hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: colorScheme.outline.withValues(alpha: 0.6),
      ),
      helperStyle: Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: colorScheme.outline),
      errorStyle: Theme.of(context).textTheme.bodySmall?.copyWith(),
      contentPadding:
          contentPadding ??
          const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colorScheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colorScheme.error, width: 1.5),
      ),
    );
  }

  Widget _buildNameField(
    TextEditingController controller,
    String label, {
    bool desktop = false,
  }) {
    return TextFormField(
      controller: controller,
      style: Theme.of(context).textTheme.bodyLarge,
      decoration: _buildM3InputDecoration(
        context: context,
        labelText: label,
        desktop: desktop,
        contentPadding: desktop
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 16)
            : const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      ),
      validator: (v) => (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
    );
  }

  Widget _buildPhoneField(ColorScheme colorScheme, {bool desktop = false}) {
    return TextFormField(
      controller: _phoneController,
      keyboardType: TextInputType.phone,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: Theme.of(context).textTheme.bodyLarge,
      decoration: _buildM3InputDecoration(
        context: context,
        labelText: 'رقم الهاتف (لتسجيل الدخول) *',
        hintText: '01xxxxxxxxx',
        desktop: desktop,
        prefixIcon: Icon(
          Icons.phone_android_rounded,
          size: 20,
          color: colorScheme.primary,
        ),
      ),
      validator: (v) {
        if (v == null || v.trim().isEmpty) return 'يرجى إدخال رقم الهاتف';
        if (!RegExp(r'^01[0125][0-9]{8}$').hasMatch(v.trim())) {
          return 'يرجى إدخال رقم هاتف مصري صحيح (11 رقم يبدأ بـ 01)';
        }
        return null;
      },
    );
  }

  Widget _buildNationalIdField(
    ColorScheme colorScheme, {
    bool desktop = false,
  }) {
    return TextFormField(
      controller: _nationalIdController,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(14),
      ],
      style: Theme.of(context).textTheme.bodyLarge,
      decoration: _buildM3InputDecoration(
        context: context,
        labelText: 'الرقم القومي (14 رقم) للباسورد *',
        helperText:
            'يُعتمد الرقم القومي ككلمة مرور افتراضية لتسجيل دخول المندوب',
        desktop: desktop,
        prefixIcon: Icon(
          Symbols.credit_card_rounded,
          size: 20,
          color: colorScheme.primary,
        ),
      ),
      validator: (v) {
        if (v == null || v.trim().isEmpty) return 'يرجى إدخال الرقم القومي';
        if (v.trim().length != 14)
          return 'الرقم القومي يجب أن يتكون من 14 رقماً';
        return null;
      },
    );
  }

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
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _buildNameField(_firstNameController, 'الاسم الأول *'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildNameField(_secondNameController, 'اسم الأب *'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildNameField(_thirdNameController, 'اللقب *'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildPhoneField(colorScheme),
            const SizedBox(height: 12),
            _buildNationalIdField(colorScheme),
          ],
        ),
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
              title: 'الصورة الشخصية للمندوب *',
              subtitle: 'صورة واضحة للوجه بخلفية مضيئة',
              icon: Icons.account_circle_rounded,
              file: _profileImage,
              onPick: () => _pickImage((f) => _profileImage = f),
              onRemove: () => setState(() => _profileImage = null),
            ),
            const Divider(height: 20),
            _buildImagePickerTile(
              title: 'بطاقة الرقم القومي (الوجه) *',
              subtitle: 'صورة واضحة لوجه البطاقة القومية',
              icon: Icons.featured_play_list_rounded,
              file: _nationalIdFront,
              onPick: () => _pickImage((f) => _nationalIdFront = f),
              onRemove: () => setState(() => _nationalIdFront = null),
            ),
            const Divider(height: 20),
            _buildImagePickerTile(
              title: 'بطاقة الرقم القومي (الظهر) *',
              subtitle: 'صورة واضحة لظهر البطاقة القومية',
              icon: Icons.flip_rounded,
              file: _nationalIdBack,
              onPick: () => _pickImage((f) => _nationalIdBack = f),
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
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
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
        if (file != null)
          IconButton(
            icon: Icon(Icons.close_rounded, color: colorScheme.error, size: 20),
            onPressed: onRemove,
            tooltip: 'حذف',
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
            label: Text('اختيار', style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    );
  }

  /// كارت الدفع الإلكتروني عبر Paymob بعد انتهاء العرض الترويجي.
  Widget _buildPaymobCard(ColorScheme colorScheme) {
    return AddDelegatePaymobCard(
      companyUID: _companyUID,
      colorScheme: colorScheme,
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
      height: 64,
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
                    Text(
                      'مناديب الشركة',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Icon(
                      Icons.chevron_left_rounded,
                      size: 16,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    Text(
                      l10n?.addDelegate ?? 'إضافة مندوب',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                Text(
                  'إضافة مندوب لمنظمة جديدة',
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
        title: 'البيانات الشخصية للمندوب',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _buildNameField(
                    _firstNameController,
                    'الاسم الأول *',
                    desktop: true,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildNameField(
                    _secondNameController,
                    'اسم الأب *',
                    desktop: true,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildNameField(
                    _thirdNameController,
                    'اللقب *',
                    desktop: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildPhoneField(colorScheme, desktop: true),
            const SizedBox(height: 16),
            _buildNationalIdField(colorScheme, desktop: true),
          ],
        ),
      ),
      const SizedBox(height: 16),
      AddDelegateSectionCard(
        icon: Icons.upload_file_rounded,
        title: 'المستندات والصور المرفقة',
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AddDelegateImageSlot(
                key: const ValueKey('add_delegate_slot_profile'),
                title: 'الصورة الشخصية للمندوب *',
                subtitle: 'صورة واضحة للوجه بخلفية مضيئة',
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
                title: 'بطاقة الرقم القومي (الوجه) *',
                subtitle: 'صورة واضحة لوجه البطاقة القومية',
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
                title: 'بطاقة الرقم القومي (الظهر) *',
                subtitle: 'صورة واضحة لظهر البطاقة القومية',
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
      if (!_isFreePromotion) ...[
        const SizedBox(height: 16),
        AddDelegateSectionCard(
          key: const ValueKey('add_delegate_payment_section'),
          icon: Symbols.payments_rounded,
          title:
              'الاشتراك والدفع الإلكتروني (${SubscriptionCycleHelper.getRemainingMonthsInCycle()} أشهر - ${SubscriptionCycleHelper.formatEgp(SubscriptionCycleHelper.getProratedSubscriptionFee(null, _companyUID))} ج.م)',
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
              child: SingleChildScrollView(
                key: const ValueKey('add_delegate_summary_scroll'),
                padding: const EdgeInsetsDirectional.fromSTEB(12, 20, 24, 32),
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
                      isFree: _isFreePromotion,
                      isBusy: _isSubmitting || _submitSucceeded,
                      onSubmit: _submit,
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
                  'ملخص الطلب',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                AddDelegateSummaryLine(
                  label: 'السلسلة الأساسية',
                  value: selection.kept.isEmpty
                      ? '—'
                      : selection.kept.first.name,
                ),
                const SizedBox(height: 4),
                Text(
                  'بعد الاعتماد يتربط المندوب تلقائياً بكل سلاسل الشركة.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const Divider(height: 20),
                AddDelegateSummaryLine(
                  label: 'المندوب',
                  value: name.isEmpty ? '—' : name,
                ),
                AddDelegateSummaryLine(
                  label: 'رقم الهاتف',
                  value: phone.isEmpty ? '—' : phone,
                  ltrValue: phone.isNotEmpty,
                ),
                AddDelegateSummaryLine(label: 'الصور', value: '$images من 3'),
                const Divider(height: 20),
                AddDelegateSummaryLine(
                  label: 'تكلفة الاشتراك',
                  value: _isFreePromotion
                      ? 'مجاناً 0 ج.م'
                      : '${SubscriptionCycleHelper.formatEgp(fee)} ج.م',
                  emphasize: true,
                ),
                const SizedBox(height: 16),
                AddDelegateSubmitButton(
                  isFree: _isFreePromotion,
                  isBusy: _isSubmitting || _submitSucceeded,
                  onSubmit: _submit,
                ),
                const SizedBox(height: 8),
                TextButton(
                  key: const ValueKey('add_delegate_cancel'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: _isSubmitting
                      ? null
                      : () => Navigator.of(context).maybePop(),
                  child: const Text('إلغاء'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
