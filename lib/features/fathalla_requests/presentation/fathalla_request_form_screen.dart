import 'dart:async';

import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/money.dart';
import 'package:delegate_app/core/design/motion.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/design/widgets/menus.dart';
import 'package:delegate_app/core/design/widgets/sheets.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/data/base_chain.dart';
import 'package:delegate_app/features/admin/domain/subscription_submit_failure.dart';
import 'package:delegate_app/features/auth/domain/delegate_login_validator.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_draft_store.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_docs.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_repository.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_request_failure_text.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/widgets/fathalla_paper_card.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_inner_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Where a paper comes from.
enum FathallaPaperSource { camera, gallery, files }

/// Opens the picker of [source]; null when the person closed it.
typedef FathallaPaperPicker =
    Future<FathallaPaperFile?> Function(FathallaPaperSource source);

/// «ورق فتح الله ماركت» (TAS-1190): the website's three steps (details, seven
/// papers, review and send) for a new delegate of the base chain. Pops true
/// when the request was sent. The form is kept on the device until then.
class FathallaRequestFormScreen extends StatefulWidget {
  const FathallaRequestFormScreen({
    super.key,
    required this.supervisor,
    required this.chain,
    this.inShell = false,
    this.repository,
    this.draftStore,
    this.picker,
  });

  final Delegate supervisor;
  final BaseChain chain;
  final bool inShell;

  /// Tests only.
  final FathallaRequestRepository? repository;
  final FathallaDraftStore? draftStore;
  final FathallaPaperPicker? picker;

  @override
  State<FathallaRequestFormScreen> createState() =>
      _FathallaRequestFormScreenState();
}

class _FathallaRequestFormScreenState extends State<FathallaRequestFormScreen> {
  late final _repo = widget.repository ?? FathallaRequestRepository();
  late final _store =
      widget.draftStore ??
      FathallaDraftStore(
        userUid: widget.supervisor.uid,
        companyUID: widget.supervisor.companyUID,
      );

  final _infoForm = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _firstName = TextEditingController();
  final _middleName = TextEditingController();
  final _lastName = TextEditingController();
  final _motherName = TextEditingController();
  final _nationalId = TextEditingController();
  final _phone = TextEditingController();
  final _receiptCode = TextEditingController();
  final _electronicCode = TextEditingController();
  late final _paperKeys = {
    for (final p in FathallaPaper.values) p: GlobalKey(),
  };

  String _gender = 'Male';
  String _city = '';
  FathallaPapers _papers = const FathallaPapers();
  final _secondOption = <FathallaPaper, bool>{};
  late FathallaRequestIds _ids = _repo.newIds();
  String? _companyType;

  /// The delegate price of this company; null until its type was read.
  int? _price;

  bool _loading = true;
  bool _restored = false;
  int _step = 0;
  bool _showPaperErrors = false;

  /// Checking a step or sending the request.
  bool _busy = false;
  bool _sending = false;
  bool _done = false;
  Timer? _saveTimer;

  FathallaPersonalInfo get _info => FathallaPersonalInfo(
    firstName: _firstName.text,
    middleName: _middleName.text,
    lastName: _lastName.text,
    motherName: _motherName.text,
    nationalId: _nationalId.text,
    phone: _phone.text,
    gender: _gender,
    city: _city,
  );

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      _save();
    }
    for (final c in [
      _firstName,
      _middleName,
      _lastName,
      _motherName,
      _nationalId,
      _phone,
      _receiptCode,
      _electronicCode,
    ]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final draft = await _store.load();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (draft == null) return;
      _ids = draft.ids;
      _restored = !draft.info.isEmpty || !draft.papers.isEmpty;
      _fill(draft.info, draft.papers);
    });
    unawaited(_loadCompanyType());
  }

  /// Only the shown amount needs it: sending reads the company again.
  Future<void> _loadCompanyType() async {
    try {
      final type = await _repo.companyType(
        org: widget.chain.uid,
        co: widget.supervisor.companyUID,
      );
      if (!mounted) return;
      setState(() {
        _companyType = type;
        _price = fathallaDelegatePrice(type);
      });
    } catch (_) {
      // The amount stays hidden.
    }
  }

  void _fill(FathallaPersonalInfo i, FathallaPapers p) {
    _firstName.text = i.firstName;
    _middleName.text = i.middleName;
    _lastName.text = i.lastName;
    _motherName.text = i.motherName;
    _nationalId.text = i.nationalId;
    _phone.text = i.phone;
    _gender = i.gender;
    _city = i.city;
    _papers = p;
    _receiptCode.text = p.receiptCode;
    _electronicCode.text = p.electronicCode;
    _secondOption
      ..clear()
      ..addAll({
        for (final MapEntry(key: k, value: f) in p.files.entries)
          k: f.secondOption,
      });
  }

  Future<void> _save() =>
      _store.save(FathallaSavedDraft(info: _info, papers: _papers, ids: _ids));

  void _changed() {
    if (_done) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), _save);
  }

  void _setPapers(FathallaPapers next) {
    setState(() => _papers = next);
    _changed();
  }

  Future<void> _discardDraft() async {
    final l = AppLocalizations.of(context)!;
    final yes = await showTashilDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.fatDraftDiscardTitle),
        content: Text(l.fatDraftDiscardBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(l.fatDraftDiscard),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    _saveTimer?.cancel();
    await _store.clear();
    if (!mounted) return;
    setState(() {
      _restored = false;
      _showPaperErrors = false;
      _ids = _repo.newIds();
      _fill(const FathallaPersonalInfo(), const FathallaPapers());
    });
    _infoForm.currentState?.reset();
  }

  void _goTo(int step) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _step = step);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Runs a check or the send; a failure is shown and returns false.
  Future<bool> _guard(Future<void> Function() job) async {
    final l = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _busy = true);
    try {
      await job();
      return true;
    } on SubscriptionSubmitFailure catch (f) {
      if (mounted) showTashilSnackBar(context, fathallaFailureText(l, f));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _next() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    switch (_step) {
      case 0:
        if (!_infoForm.currentState!.validate()) return;
        final ok = await _guard(_checkIdentity);
        if (ok && mounted) _goTo(1);
      case 1:
        if (!_papers.isValid) return _showMissingPapers();
        final ok = await _guard(() => _repo.checkCodes(_papers.codes, _ids));
        if (ok && mounted) _goTo(2);
      default:
        await _send();
    }
  }

  /// Like the website: a duplicate stops here, a check that could not run does
  /// not, because sending checks again.
  Future<void> _checkIdentity() async {
    try {
      await _repo.checkDuplicate(_info, widget.supervisor.companyUID);
    } on SubscriptionSubmitFailure catch (f) {
      if (f.reason != kSubmitDuplicateCheckFailed) rethrow;
    }
  }

  void _showMissingPapers() {
    setState(() => _showPaperErrors = true);
    final first = FathallaPaper.values.firstWhere(
      (p) => _papers.missing.contains(p) || _papers.codeProblem(p) != null,
    );
    final target = _paperKeys[first]!.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: TashilMotion.scaled(
          context,
          TashilEasing.emphasizedDecelerate.duration,
        ),
        curve: TashilEasing.emphasizedDecelerate.curve,
      );
    }
    showTashilSnackBar(context, AppLocalizations.of(context)!.fatFixPapers);
  }

  Future<void> _send() async {
    final l = AppLocalizations.of(context)!;
    final s = widget.supervisor;
    _saveTimer?.cancel();
    // The ids must be on the device before anything is written.
    await _save();
    if (!mounted) return;
    setState(() => _sending = true);
    var earlier = false;
    final ok = await _guard(
      () async => earlier = await _repo.submit(
        ctx: FathallaRequestContext(
          organizationUID: widget.chain.uid,
          organizationName: widget.chain.name,
          companyUID: s.companyUID,
          companyName: s.companyName,
          companyType: _companyType,
          staffUid: s.uid,
          staffName: s.fullName,
        ),
        info: _info,
        papers: _papers,
        ids: _ids,
      ),
    );
    if (ok) {
      _done = true;
      await _store.clear();
    }
    if (!mounted) return;
    setState(() => _sending = false);
    if (!ok) return;
    showTashilSnackBar(context, earlier ? l.fatSentEarlier : l.fatSent);
    Navigator.of(context).pop(true);
  }

  Future<void> _pick(FathallaPaper paper) async {
    final l = AppLocalizations.of(context)!;
    final source = await showActionSheet<FathallaPaperSource>(
      context: context,
      title: fathallaPaperTitle(l, paper),
      groups: [
        [
          if (!kIsWeb)
            SheetAction(
              label: l.fatFromCamera,
              value: FathallaPaperSource.camera,
              icon: Icons.photo_camera_rounded,
            ),
          SheetAction(
            label: l.fatFromGallery,
            value: FathallaPaperSource.gallery,
            icon: Icons.photo_library_rounded,
          ),
          SheetAction(
            label: l.fatFromFiles,
            value: FathallaPaperSource.files,
            icon: Icons.upload_file_rounded,
          ),
        ],
      ],
    );
    if (source == null || !mounted) return;
    try {
      final picked = await (widget.picker ?? pickFathallaPaper)(source);
      if (picked == null || !mounted) return;
      final problem = fathallaFileProblem(
        paper,
        picked.name,
        await picked.file.length(),
      );
      if (!mounted) return;
      if (problem != null) {
        showTashilSnackBar(context, switch (problem) {
          FathallaFileProblem.type => l.fatFileType,
          FathallaFileProblem.size => l.fatFileSize(paper.maxMb),
          FathallaFileProblem.empty => l.fatFileEmpty,
        });
        return;
      }
      final kept = await _store.keep(
        paper,
        FathallaPaperFile(
          file: picked.file,
          name: picked.name,
          secondOption: _secondOption[paper] ?? false,
        ),
      );
      if (!mounted) return;
      _setPapers(_papers.copyWith(files: {..._papers.files, paper: kept}));
    } catch (e) {
      debugPrint('TAS-1190 pick failed: $e');
      if (mounted) showTashilSnackBar(context, l.fatPickFailed);
    }
  }

  void _setSecondOption(FathallaPaper paper, bool second) {
    _secondOption[paper] = second;
    final file = _papers.files[paper];
    _setPapers(
      file == null
          ? _papers
          : _papers.copyWith(
              files: {
                ..._papers.files,
                paper: FathallaPaperFile(
                  file: file.file,
                  name: file.name,
                  secondOption: second,
                ),
              },
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final body = _loading
        ? const Center(child: DelayedLoadingIndicator())
        : Column(
            children: [
              Expanded(
                child: SnackBarClearance(
                  builder: (context, clearance) => SingleChildScrollView(
                    key: const ValueKey('fathalla_form_scroll'),
                    controller: _scroll,
                    padding: EdgeInsetsDirectional.only(
                      start: TashilSpacing.page,
                      end: TashilSpacing.page,
                      top: TashilSpacing.page,
                      bottom: TashilSpacing.xl + clearance,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: HrInnerPageWidth.form,
                        ),
                        child: AbsorbPointer(
                          absorbing: _busy,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _progress(l),
                              const SizedBox(height: TashilSpacing.lg),
                              switch (_step) {
                                0 => _infoStep(l),
                                1 => _papersStep(l),
                                _ => _reviewStep(l),
                              },
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Messages open above a Scaffold's own bar, not over it.
              if (widget.inShell) _bottomBar(l),
            ],
          );
    return PopScope(
      canPop: _step == 0 && !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy && _step > 0) _goTo(_step - 1);
      },
      child: widget.inShell
          ? Material(type: MaterialType.transparency, child: body)
          : Scaffold(
              appBar: AppBar(title: Text(l.fatTitle)),
              bottomNavigationBar: _loading
                  ? null
                  : Padding(
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.viewInsetsOf(context).bottom,
                      ),
                      child: SafeArea(top: false, child: _bottomBar(l)),
                    ),
              body: SafeArea(child: body),
            ),
    );
  }

  Widget _progress(AppLocalizations l) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: TashilSpacing.sm,
      children: [
        Text(
          l.fatStepOf(_step + 1),
          style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
        ),
        Semantics(
          header: true,
          child: Text(
            [l.fatStepInfo, l.fatStepPapers, l.fatStepReview][_step],
            style: text.titleLarge,
          ),
        ),
        ExcludeSemantics(
          child: LinearProgressIndicator(value: (_step + 1) / 3),
        ),
      ],
    );
  }

  Widget _bottomBar(AppLocalizations l) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(
      TashilSpacing.page,
      TashilSpacing.sm,
      TashilSpacing.page,
      TashilSpacing.lg,
    ),
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: HrInnerPageWidth.form),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: TashilSpacing.sm,
          children: [
            if (_sending)
              Semantics(liveRegion: true, child: Text(l.fatSending)),
            Row(
              spacing: TashilSpacing.sm,
              children: [
                if (_step > 0)
                  TextButton(
                    key: const ValueKey('fathalla_previous'),
                    onPressed: _busy ? null : () => _goTo(_step - 1),
                    child: Text(l.fatPrevious),
                  ),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('fathalla_next'),
                    onPressed: _busy ? null : _next,
                    child: _busy
                        ? const TashilLoadingIndicator(size: 24)
                        : Text(
                            [
                              l.fatNextPapers,
                              l.fatNextReview,
                              l.fatSend,
                            ][_step],
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget _note(IconData icon, String message) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      spacing: TashilSpacing.sm,
      children: [
        Icon(icon, size: 20, color: scheme.onSurfaceVariant),
        Expanded(
          child: Text(
            message,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  Widget _infoStep(AppLocalizations l) {
    final emirates = _info.isEmirates;
    String? name(String? v, bool required) =>
        switch (FathallaPersonalInfo.nameProblem(v ?? '', required: required)) {
          FathallaNameProblem.missing => l.fatFieldRequired,
          FathallaNameProblem.short => l.fatNameShort,
          null => null,
        };
    Widget nameField(
      String key,
      TextEditingController controller,
      String label, {
      bool required = true,
    }) => TashilTextFormField(
      key: ValueKey('fathalla_$key'),
      controller: controller,
      label: label,
      isRequired: required,
      textInputAction: TextInputAction.next,
      onChanged: (_) => _changed(),
      validator: (v) => name(v, required),
    );
    final labels = Theme.of(context).textTheme.labelLarge;
    return Form(
      key: _infoForm,
      child: FormColumn(
        maxWidth: HrInnerPageWidth.form,
        children: [
          if (_restored)
            Row(
              children: [
                Expanded(
                  child: _note(Icons.history_rounded, l.fatDraftRestored),
                ),
                TextButton(
                  key: const ValueKey('fathalla_discard_draft'),
                  onPressed: _discardDraft,
                  child: Text(l.fatDraftDiscard),
                ),
              ],
            ),
          const RequiredFieldsNote(),
          nameField('first_name', _firstName, l.fatFirstName),
          nameField(
            'middle_name',
            _middleName,
            l.fatMiddleName,
            required: !emirates,
          ),
          nameField('last_name', _lastName, l.fatLastName),
          nameField(
            'mother_name',
            _motherName,
            l.fatMotherName,
            required: !emirates,
          ),
          TashilTextFormField(
            key: const ValueKey('fathalla_national_id'),
            controller: _nationalId,
            label: l.fatNationalId,
            isRequired: true,
            supportingText: l.fatNationalIdHint,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩۰-۹]')),
              LengthLimitingTextInputFormatter(delegateIdMaxDigits),
            ],
            onChanged: (_) {
              // The Emirates ID turns three fields optional.
              setState(() {});
              _changed();
            },
            validator: (v) {
              if ((v ?? '').trim().isEmpty) return l.fatFieldRequired;
              if (!isValidDelegateId(v!)) return l.adfInvalidNationalId;
              return isPlausibleNewDelegateId(v)
                  ? null
                  : l.adfImpossibleNationalId;
            },
          ),
          TashilTextFormField(
            key: const ValueKey('fathalla_phone'),
            controller: _phone,
            label: l.fatPhone,
            isRequired: true,
            supportingText: l.fatPhoneHint,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            onChanged: (_) => _changed(),
            validator: (v) {
              if ((v ?? '').trim().isEmpty) return l.fatFieldRequired;
              return isDelegateMobile(v!) ? null : l.fatPhoneInvalid;
            },
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: TashilSpacing.sm,
            children: [
              Text(l.fatGender, style: labels),
              ButtonGroup<String>(
                variant: ButtonGroupVariant.connected,
                expand: true,
                items: [
                  ButtonGroupItem(value: 'Male', label: l.male),
                  ButtonGroupItem(value: 'Female', label: l.female),
                ],
                selected: {_gender},
                onSelectionChanged: (s) {
                  setState(() => _gender = s.first);
                  _changed();
                },
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: TashilSpacing.sm,
            children: [
              DefaultTextStyle.merge(
                style: labels,
                child: emirates
                    ? Text(l.fatCity)
                    : RequiredLabel(l.fatCity, maxLines: null),
              ),
              MenuSelectField<String>(
                key: const ValueKey('fathalla_city'),
                value: _city.isEmpty ? null : _city,
                hintText: l.fatCityHint,
                leadingIcon: Icons.location_city_rounded,
                options: [
                  for (final c in kFathallaCities)
                    MenuSelectOption(value: c, label: c),
                ],
                onChanged: (c) {
                  setState(() => _city = c);
                  _changed();
                },
                validator: (_) =>
                    _city.isEmpty && !emirates ? l.fatFieldRequired : null,
              ),
            ],
          ),
          if (!kIsWeb) _note(Icons.save_rounded, l.fatDraftNote),
        ],
      ),
    );
  }

  int _readyCount() => FathallaPaper.values
      .where(
        (p) =>
            (_papers.sentFiles[p] != null ||
                (p == FathallaPaper.paymentReceipt &&
                    _papers.deductedFromCompany)) &&
            _papers.codeProblem(p) == null,
      )
      .length;

  Widget _papersStep(AppLocalizations l) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: TashilSpacing.md,
    children: [
      Text(
        l.fatPapersReady(_readyCount()),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      _note(Icons.info_outline_rounded, l.fatPapersTypes),
      const RequiredFieldsNote(),
      for (final p in FathallaPaper.values)
        KeyedSubtree(
          key: _paperKeys[p],
          child: FathallaPaperCard(
            paper: p,
            papers: _papers,
            secondOption: _secondOption[p] ?? false,
            amount: p == FathallaPaper.electronicReceipt
                ? kFathallaElectronicFee
                : _price,
            showErrors: _showPaperErrors,
            onPick: () => _pick(p),
            onRemove: () => _setPapers(
              _papers.copyWith(files: {..._papers.files}..remove(p)),
            ),
            onSecondOption: (v) => _setSecondOption(p, v),
            onDeducted: (v) =>
                _setPapers(_papers.copyWith(deductedFromCompany: v)),
            codeController: switch (p) {
              FathallaPaper.paymentReceipt => _receiptCode,
              FathallaPaper.electronicReceipt => _electronicCode,
              _ => null,
            },
            onCodeChanged: (v) => _setPapers(
              p == FathallaPaper.paymentReceipt
                  ? _papers.copyWith(receiptCode: v)
                  : _papers.copyWith(electronicCode: v),
            ),
          ),
        ),
    ],
  );

  Widget _reviewStep(AppLocalizations l) {
    final info = _info;
    final own = _papers.deductedFromCompany ? 0 : _price;
    final total = own == null ? null : kFathallaElectronicFee + own;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: TashilSpacing.md,
      children: [
        _reviewCard(l.fatReviewInfo, () => _goTo(0), [
          (l.fatReviewName, info.fullName),
          if (info.motherName.trim().isNotEmpty)
            (l.fatMotherName, info.motherName.trim()),
          (l.fatNationalId, Bidi.ltr(info.cleanNationalId)),
          (l.fatPhone, Bidi.ltr(info.cleanPhone)),
          (l.fatGender, info.gender == 'Male' ? l.male : l.female),
          if (info.city.isNotEmpty) (l.fatCity, info.city),
        ]),
        _reviewCard(l.fatReviewPapers(_readyCount()), () => _goTo(1), [
          for (final p in FathallaPaper.values)
            (fathallaPaperTitle(l, p), _paperState(l, p)),
          if (total != null)
            (l.fatTotalReceipts, Money.formatEgp(total.toDouble())),
        ]),
        _note(Icons.info_outline_rounded, l.fatReviewNote),
      ],
    );
  }

  String _paperState(AppLocalizations l, FathallaPaper p) {
    if (p == FathallaPaper.paymentReceipt && _papers.deductedFromCompany) {
      return l.fatReviewDeducted;
    }
    final file = _papers.files[p];
    if (file == null) return l.fatNotAttached;
    final code = _papers.codeOf(p);
    if (code != null) return l.fatNumber(Bidi.ltr(code));
    if (p.hasVariant) {
      final labels = fathallaVariantLabels(l, p);
      return file.secondOption ? labels.$2 : labels.$1;
    }
    return Bidi.ltr(fathallaFileExtension(file.name).toUpperCase());
  }

  Widget _reviewCard(
    String title,
    VoidCallback onEdit,
    List<(String, String)> lines,
  ) {
    final l = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(TashilSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: TashilSpacing.sm,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: text.titleMedium)),
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_rounded),
                  label: Text(l.fatEdit, semanticsLabel: '${l.fatEdit} $title'),
                ),
              ],
            ),
            for (final (label, value) in lines) _reviewLine(label, value),
          ],
        ),
      ),
    );
  }

  /// The value beside its label; under it with a large font, so an ID or a
  /// mobile number is never cut in the middle.
  Widget _reviewLine(String label, String value) {
    final text = Theme.of(context).textTheme;
    final stacked = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    final name = Text(
      label,
      style: text.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
    return MergeSemantics(
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                name,
                Text(value, style: text.bodyLarge),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: TashilSpacing.md,
              children: [
                Expanded(child: name),
                Expanded(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: text.bodyLarge,
                  ),
                ),
              ],
            ),
    );
  }
}

/// Camera and gallery through image_picker (photos are made smaller, the
/// personal photo may be 5 MB at most), files through the system's file picker.
Future<FathallaPaperFile?> pickFathallaPaper(FathallaPaperSource source) async {
  if (source == FathallaPaperSource.files) {
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: kFathallaPaperExtensions,
    );
    return f == null ? null : FathallaPaperFile(file: f.xFile, name: f.name);
  }
  final x = await ImagePicker().pickImage(
    source: source == FathallaPaperSource.camera
        ? ImageSource.camera
        : ImageSource.gallery,
    imageQuality: 85,
    maxWidth: 2400,
    maxHeight: 2400,
  );
  return x == null ? null : FathallaPaperFile(file: x, name: x.name);
}
