import 'package:delegate_app/features/marketing_search/presentation/marketing_search_l10n.dart';
import 'package:material_ui/material_ui.dart';

import 'package:collection/collection.dart';
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';

import '../bloc/marketing_search_state.dart';
import 'company_result_card.dart';
import 'delegate_result_card.dart';

/// قسم عرض نتائج البحث
/// Search results section widget
class SearchResultsSection extends StatelessWidget {
  final MarketingSearchState state;

  /// Cards beside each other: more than one on a desktop page (TAS-1162),
  /// where the count is in the title and the other states are centred.
  final int? desktopColumns;

  const SearchResultsSection({
    super.key,
    required this.state,
    this.desktopColumns,
  });

  Widget _buildDesktop(BuildContext context, int columns) {
    final state = this.state;
    final cards = switch (state) {
      CompanySearchSuccess() => [
        for (final c in state.companies) CompanyResultCard(company: c),
      ],
      DelegateSearchSuccess() => [
        for (final d in state.delegates) DelegateResultCard(delegate: d),
      ],
      _ => null,
    };
    if (cards == null) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(top: TashilSpacing.xxl),
        child: Center(
          child: state is MarketingSearchInitial
              ? EmptyState(
                  icon: Icons.search_rounded,
                  title: searchL10n(context).msrNotSearched,
                  message: searchL10n(context).msrUseFields,
                )
              : _buildStateContent(context),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          searchL10n(context).msrResultsCount(Bidi.ltr('${cards.length}')),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: TashilSpacing.md),
        for (final row in cards.slices(columns))
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: TashilSpacing.md),
            child: desktopCardRow(row, columns: columns),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final columns = desktopColumns;
    if (columns != null) return _buildDesktop(context, columns);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // عنوان القسم
        Text(
          searchL10n(context).msrResults,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: TashilSpacing.sm),

        // عرض النتائج حسب الحالة
        _buildStateContent(context),
      ],
    );
  }

  Widget _buildStateContent(BuildContext context) {
    return switch (state) {
      MarketingSearchInitial() => _buildInitialState(context),
      MarketingSearchLoading() => _buildLoadingState(context),
      CompanySearchSuccess() => _buildCompanyResults(
        context,
        state as CompanySearchSuccess,
      ),
      DelegateSearchSuccess() => _buildDelegateResults(
        context,
        state as DelegateSearchSuccess,
      ),
      MarketingSearchEmpty() => _buildEmptyState(
        context,
        state as MarketingSearchEmpty,
      ),
      MarketingSearchError() => _buildErrorState(
        context,
        state as MarketingSearchError,
      ),
      _ => _buildInitialState(context),
    };
  }

  /// حالة البداية - لم يتم البحث بعد (TAS-392: kit EmptyState).
  Widget _buildInitialState(BuildContext context) {
    return Center(
      child: EmptyState(
        icon: Icons.search_rounded,
        title: searchL10n(context).msrNotSearched,
        message: searchL10n(context).msrUseFields,
      ),
    );
  }

  Widget _buildLoadingState(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(TashilSpacing.xl),
      child: Column(
        children: [
          const TashilLoadingIndicator(),
          const SizedBox(height: TashilSpacing.md),
          Text(
            searchL10n(context).msrSearching,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// نتائج البحث عن الشركات
  Widget _buildCompanyResults(
    BuildContext context,
    CompanySearchSuccess state,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // عدد النتائج
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: TashilSpacing.md,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(TashilRadius.small),
          ),
          child: Text(
            searchL10n(context).msrFoundCompanies(state.companies.length),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        const SizedBox(height: TashilSpacing.md),

        // قائمة الشركات
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: state.companies.length,
          separatorBuilder: (context, index) =>
              const SizedBox(height: TashilSpacing.md),
          itemBuilder: (context, index) {
            return CompanyResultCard(company: state.companies[index]);
          },
        ),
      ],
    );
  }

  /// نتائج البحث عن المندوبين
  Widget _buildDelegateResults(
    BuildContext context,
    DelegateSearchSuccess state,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // عدد النتائج
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: TashilSpacing.md,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: colorScheme.secondaryContainer,
            borderRadius: BorderRadius.circular(TashilRadius.small),
          ),
          child: Text(
            searchL10n(context).msrFoundDelegates(state.delegates.length),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSecondaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        const SizedBox(height: TashilSpacing.md),

        // قائمة المندوبين
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: state.delegates.length,
          separatorBuilder: (context, index) =>
              const SizedBox(height: TashilSpacing.md),
          itemBuilder: (context, index) {
            return DelegateResultCard(delegate: state.delegates[index]);
          },
        ),
      ],
    );
  }

  /// حالة عدم وجود نتائج
  Widget _buildEmptyState(BuildContext context, MarketingSearchEmpty state) {
    final isCompany = state.searchType == 'company';
    return EmptyState(
      icon: Icons.search_off_rounded,
      title: isCompany
          ? searchL10n(context).msrNoCompanies
          : searchL10n(context).msrNoDelegates,
      message: searchL10n(context).msrQuery(state.searchQuery),
    );
  }

  Widget _buildErrorState(BuildContext context, MarketingSearchError state) {
    return EmptyState(
      icon: Icons.error_outline_rounded,
      title: searchL10n(context).msrError,
      message: state.message,
    );
  }
}
