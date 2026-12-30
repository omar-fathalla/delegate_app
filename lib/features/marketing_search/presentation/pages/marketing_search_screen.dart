import 'package:delegate_app/features/marketing_search/presentation/marketing_search_l10n.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'dart:developer' as developer;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';

import '../../../../injection_container.dart' as di;
import '../../../auth/data/datasources/auth_local_data_source.dart';
import '../bloc/marketing_search_bloc.dart';
import '../bloc/marketing_search_event.dart';
import '../bloc/marketing_search_state.dart';
import '../widgets/company_search_section.dart';
import '../widgets/delegate_search_section.dart';
import '../widgets/search_results_section.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';

/// صفحة البحث الموحدة للتسويق
/// Unified marketing search screen for companies and delegates
class MarketingSearchScreen extends StatelessWidget {
  final String? organizationUID;

  /// Inside the desktop shell (TAS-1162): no app bar of its own, the search
  /// on one toolbar row and the results beside each other.
  final bool desktop;

  const MarketingSearchScreen({
    super.key,
    this.organizationUID,
    this.desktop = false,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => di.sl<MarketingSearchBloc>(),
      child: _MarketingSearchView(
        organizationUID: organizationUID,
        desktop: desktop,
      ),
    );
  }
}

class _MarketingSearchView extends StatefulWidget {
  final String? organizationUID;
  final bool desktop;

  const _MarketingSearchView({
    required this.organizationUID,
    required this.desktop,
  });

  @override
  State<_MarketingSearchView> createState() => _MarketingSearchViewState();
}

class _MarketingSearchViewState extends State<_MarketingSearchView> {
  _SearchMode _mode = _SearchMode.company;

  final TextEditingController _companyNameController = TextEditingController();
  final TextEditingController _delegateNameController = TextEditingController();
  final TextEditingController _phoneNumberController = TextEditingController();
  String? _actualOrganizationUID;

  @override
  void initState() {
    super.initState();
    _initializeOrganizationUID();
  }

  /// Initialize organization UID from parameter or cached user data
  void _initializeOrganizationUID() {
    if (widget.organizationUID != null) {
      _actualOrganizationUID = widget.organizationUID;
      developer.log(
        '🏢 [Marketing Search] استخدام organizationUID من المعامل: $_actualOrganizationUID',
      );
    } else {
      final authLocalDataSource = di.sl<AuthLocalDataSource>();
      // TAS-548: the current session first («تذكرني» may be off).
      final cachedDelegate = CurrentSession.orFallback(
        authLocalDataSource.getCachedDelegateData,
      );
      if (cachedDelegate != null) {
        _actualOrganizationUID = cachedDelegate.organizationUID;
        developer.log(
          '🏢 [Marketing Search] استخدام organizationUID من البيانات المحفوظة: $_actualOrganizationUID',
        );
      } else {
        developer.log('❌ [Marketing Search] لم يتم العثور على organizationUID');
      }
    }
  }

  @override
  void dispose() {
    _companyNameController.dispose();
    _delegateNameController.dispose();
    _phoneNumberController.dispose();
    super.dispose();
  }

  /// Handle company search
  void _onSearchCompany() {
    final companyName = _companyNameController.text.trim();

    if (companyName.isEmpty) {
      _showSnackBar(searchL10n(context).msrEnterCompanyCode);
      return;
    }

    if (_actualOrganizationUID == null) {
      _showSnackBar(searchL10n(context).msrNoOrgError);
      return;
    }

    developer.log('🔍 [Marketing Search] البحث عن شركة: $companyName');

    context.read<MarketingSearchBloc>().add(
      SearchCompanyRequested(
        organizationUID: _actualOrganizationUID!,
        companyName: companyName,
      ),
    );

    // إخفاء لوحة المفاتيح
    FocusScope.of(context).unfocus();
  }

  /// Handle delegate search
  void _onSearchDelegate() {
    final name = _delegateNameController.text.trim();
    final phoneNumber = _phoneNumberController.text.trim();

    if (name.isEmpty && phoneNumber.isEmpty) {
      _showSnackBar(searchL10n(context).msrEnterDelegate);
      return;
    }

    if (_actualOrganizationUID == null) {
      _showSnackBar(searchL10n(context).msrNoOrgError);
      return;
    }

    developer.log(
      '🔍 [Marketing Search] البحث عن مندوب: name="$name", phone="$phoneNumber"',
    );

    context.read<MarketingSearchBloc>().add(
      SearchDelegateRequested(
        organizationUID: _actualOrganizationUID!,
        name: name.isNotEmpty ? name : null,
        phoneNumber: phoneNumber.isNotEmpty ? phoneNumber : null,
      ),
    );

    // إخفاء لوحة المفاتيح
    FocusScope.of(context).unfocus();
  }

  /// Handle clear search
  void _onClearSearch() {
    _companyNameController.clear();
    _delegateNameController.clear();
    _phoneNumberController.clear();
    context.read<MarketingSearchBloc>().add(const ClearSearchRequested());
  }

  Widget _clearButton() =>
      BlocBuilder<MarketingSearchBloc, MarketingSearchState>(
        builder: (context, state) {
          if (state is CompanySearchSuccess ||
              state is DelegateSearchSuccess ||
              state is MarketingSearchEmpty) {
            return IconButton(
              icon: const Icon(Icons.clear_all_rounded),
              tooltip: searchL10n(context).msrClearSearch,
              onPressed: _onClearSearch,
            );
          }
          return const SizedBox.shrink();
        },
      );

  Widget _modeGroup() => ButtonGroup<_SearchMode>(
    key: const Key('marketing_search_mode'),
    // C-06: one of two exclusive options is a connected group.
    variant: widget.desktop
        ? ButtonGroupVariant.connected
        : ButtonGroupVariant.standard,
    expand: !widget.desktop,
    selected: {_mode},
    onSelectionChanged: (v) => setState(() => _mode = v.first),
    items: [
      ButtonGroupItem(
        key: const Key('marketing_search_mode_company'),
        value: _SearchMode.company,
        label: searchL10n(context).msrCompany,
        icon: Icons.business_rounded,
      ),
      ButtonGroupItem(
        key: const Key('marketing_search_mode_delegate'),
        value: _SearchMode.delegate,
        label: searchL10n(context).msrDelegate,
        icon: Icons.person_rounded,
      ),
    ],
  );

  Widget _fields() => _mode == _SearchMode.company
      ? CompanySearchSection(
          key: const ValueKey('company'),
          controller: _companyNameController,
          onSearch: _onSearchCompany,
          inline: widget.desktop,
        )
      : DelegateSearchSection(
          key: const ValueKey('delegate'),
          nameController: _delegateNameController,
          phoneController: _phoneNumberController,
          onSearch: _onSearchDelegate,
          inline: widget.desktop,
        );

  Widget _buildDesktop() => DesktopContent(
    builder: (context, margin, width) => ListView(
      key: const Key('marketing_search_desktop'),
      padding: EdgeInsetsDirectional.fromSTEB(
        margin,
        0,
        margin,
        TashilSpacing.xl,
      ),
      children: [
        DesktopToolbar(
          leading: [_modeGroup(), _fields()],
          actions: [_clearButton()],
        ),
        BlocBuilder<MarketingSearchBloc, MarketingSearchState>(
          builder: (context, state) => SearchResultsSection(
            state: state,
            desktopColumns: desktopCardColumns(context, width),
          ),
        ),
      ],
    ),
  );

  /// Show snackbar message
  void _showSnackBar(String message) {
    showTashilSnackBar(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // Show error if no organization UID
    if (_actualOrganizationUID == null) {
      if (widget.desktop) {
        return Center(
          child: EmptyState(
            icon: Icons.error_outline_rounded,
            title: searchL10n(context).msrNoOrg,
            message: searchL10n(context).msrSignInAgain,
          ),
        );
      }
      return Scaffold(
        appBar: AppBar(title: Text(searchL10n(context).msrTitle)),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 64,
                color: colorScheme.error,
              ),
              const SizedBox(height: TashilSpacing.lg),
              Text(
                searchL10n(context).msrNoOrg,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colorScheme.error,
                ),
              ),
              const SizedBox(height: TashilSpacing.sm),
              Text(
                searchL10n(context).msrSignInAgain,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (widget.desktop) return _buildDesktop();

    // TAS-392: one search at a time. A connected ButtonGroup picks company or
    // delegate, so the screen keeps a single FilledButton.
    return Scaffold(
      appBar: AppBar(
        title: Text(searchL10n(context).msrTitle),
        actions: [_clearButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(TashilSpacing.lg),
        children: [
          _modeGroup(),
          const SizedBox(height: TashilSpacing.lg),
          AnimatedSwitcher(
            duration: AppMotionDurations.short4,
            child: _fields(),
          ),
          const SizedBox(height: TashilSpacing.xl),
          BlocBuilder<MarketingSearchBloc, MarketingSearchState>(
            builder: (context, state) => SearchResultsSection(state: state),
          ),
        ],
      ),
    );
  }
}

enum _SearchMode { company, delegate }
