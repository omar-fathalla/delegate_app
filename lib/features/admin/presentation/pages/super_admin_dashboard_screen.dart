import 'dart:async';
import 'dart:developer' as developer;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/features/admin/presentation/pages/company_billing_page.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/feedback/data/models/feedback_model.dart';
import 'package:delegate_app/features/feedback/domain/entities/feedback_entity.dart';
import 'package:delegate_app/features/feedback/presentation/bloc/admin_feedback_bloc.dart';
import 'package:delegate_app/features/feedback/presentation/pages/admin_feedbacks_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/manage_marketing_screen.dart';
import 'package:delegate_app/features/notifications/presentation/pages/send_notification_screen.dart';
import 'anti_fraud_audit_screen.dart';
import 'delegate_subscription_requests_page.dart';
import 'super_admin_payment_receipts_report_screen.dart';
import 'super_admin_subscription_financial_report_screen.dart';
import 'super_admin_session_control_screen.dart';
import '../../data/super_admin_dashboard_stats.dart';
import '../../../photo_permission/presentation/pages/super_admin_photos_and_permissions_screen.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:delegate_app/features/penalties/presentation/pages/penalty_rules_settings_page.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_penalties_list_page.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/wallet/presentation/pages/super_admin_wallets_screen.dart';
import 'package:delegate_app/features/private_label/presentation/pages/super_admin_private_label_permissions_screen.dart';
import 'manage_admins_screen.dart';

class SuperAdminDashboardScreen extends StatefulWidget {
  final Delegate delegate;
  final VoidCallback? onNavigateToBranches;
  final VoidCallback? onNavigateToAddBranch;
  final VoidCallback? onNavigateToCreateAdmin;
  final VoidCallback? onNavigateToSendNotification;
  final VoidCallback? onNavigateToAntiFraud;

  /// TAS-994: injectable for widget tests; defaults to the app instances.
  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;

  const SuperAdminDashboardScreen({
    super.key,
    required this.delegate,
    this.onNavigateToBranches,
    this.onNavigateToAddBranch,
    this.onNavigateToCreateAdmin,
    this.onNavigateToSendNotification,
    this.onNavigateToAntiFraud,
    this.firestore,
    this.auth,
  });

  /// TAS-994: the stats cache is static, so widget tests clear it in setUp.
  @visibleForTesting
  static void resetCacheForTesting() =>
      _SuperAdminDashboardScreenState._resetCache();

  @override
  State<SuperAdminDashboardScreen> createState() =>
      _SuperAdminDashboardScreenState();
}

class _SuperAdminDashboardScreenState extends State<SuperAdminDashboardScreen> {
  static Map<String, dynamic>? _cachedSupportStats;
  static DateTime? _cachedSupportStatsTime;

  static Map<String, dynamic>? _cachedAdminStats;
  static DateTime? _cachedAdminStatsTime;

  /// Kept across tab rebuilds on purpose; cleared only by tests.
  static void _resetCache() {
    _cachedSupportStats = null;
    _cachedSupportStatsTime = null;
    _cachedAdminStats = null;
    _cachedAdminStatsTime = null;
  }

  late final FirebaseFirestore _db =
      widget.firestore ?? FirebaseFirestore.instance;
  late final FirebaseAuth _auth = widget.auth ?? FirebaseAuth.instance;

  bool _isLoading = true;
  bool _statsLoadFailed = false;

  // Electronic Payment Receipt Stats
  int _electronicWithImageCount = 0;
  int _electronicEmptyCount = 0;
  int _electronicApprovedCount = 0;
  int _deductedFromCompanyCount = 0;
  int _totalDelegatesCount = 0;

  // TAS-89: counts are read on open / pull-to-refresh instead of through
  // realtime listeners that re-read a document on every change.
  Timer? _pendingRequestsTimer;
  static const _pendingRequestsRefreshInterval = Duration(minutes: 2);
  int _pendingDelegateRequestsCount = 0;

  // Technical Support Suggestions / Feedbacks Stats
  int _totalFeedbacksCount = 0;
  int _pendingFeedbacksCount = 0;
  int _inProgressFeedbacksCount = 0;
  int _resolvedFeedbacksCount = 0;
  List<FeedbackModel> _recentFeedbacks = [];

  @override
  void initState() {
    super.initState();
    _applyCachedDataIfAvailable();
    _loadStats();
    _refreshDelegateStatsOnOpen();
    _refreshPendingDelegateRequestsCount();
    // The tab stays alive in an IndexedStack, so keep the badge fresh with a
    // cheap count() (1 read) instead of a listener on every pending doc.
    _pendingRequestsTimer = Timer.periodic(
      _pendingRequestsRefreshInterval,
      (_) => _refreshPendingDelegateRequestsCount(),
    );
  }

  @override
  void dispose() {
    _pendingRequestsTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshPendingDelegateRequestsCount() async {
    try {
      final count = await countPendingDelegateRequests(_db);
      if (mounted) {
        setState(() {
          _pendingDelegateRequestsCount = count;
        });
      }
    } catch (e) {
      debugPrint('Error counting pending delegate requests: $e');
    }
  }

  void _refreshDelegateStatsOnOpen() {
    if (widget.delegate.role != UserRole.superAdmin) return;
    _refreshDelegateStats().catchError((Object e) {
      debugPrint('Error loading delegate stats: $e');
    });
  }

  Future<void> _refreshDelegateStats() async {
    final stats = await loadSuperAdminDelegateStats(
      _db,
      widget.delegate.organizationUID,
    );
    _applyDelegateStats(stats);
  }

  void _applyDelegateStats(SuperAdminDelegateStats stats) {
    _cachedAdminStats = {
      ...?_cachedAdminStats,
      'electronicWithImageCount': stats.withImage,
      'electronicEmptyCount': stats.emptyOrMissing,
      'electronicApprovedCount': stats.approved,
      'deductedFromCompanyCount': stats.deducted,
      'totalDelegatesCount': stats.total,
      'delegatesCount': stats.total,
    };
    _cachedAdminStatsTime = DateTime.now();

    if (mounted) {
      setState(() {
        _electronicWithImageCount = stats.withImage;
        _electronicEmptyCount = stats.emptyOrMissing;
        _electronicApprovedCount = stats.approved;
        _deductedFromCompanyCount = stats.deducted;
        _totalDelegatesCount = stats.total;
        _isLoading = false;
      });
    }
  }

  void _applyCachedDataIfAvailable() {
    if (widget.delegate.role == UserRole.technicalSupport) {
      if (_cachedSupportStats != null) {
        _totalFeedbacksCount = _cachedSupportStats!['totalFeedbacksCount'] ?? 0;
        _pendingFeedbacksCount =
            _cachedSupportStats!['pendingFeedbacksCount'] ?? 0;
        _inProgressFeedbacksCount =
            _cachedSupportStats!['inProgressFeedbacksCount'] ?? 0;
        _resolvedFeedbacksCount =
            _cachedSupportStats!['resolvedFeedbacksCount'] ?? 0;
        _recentFeedbacks = List<FeedbackModel>.from(
          _cachedSupportStats!['recentFeedbacks'] ?? [],
        );
        _isLoading = false;
      }
    } else {
      if (_cachedAdminStats != null) {
        _electronicWithImageCount =
            _cachedAdminStats!['electronicWithImageCount'] ?? 0;
        _electronicEmptyCount = _cachedAdminStats!['electronicEmptyCount'] ?? 0;
        _electronicApprovedCount =
            _cachedAdminStats!['electronicApprovedCount'] ?? 0;
        _deductedFromCompanyCount =
            _cachedAdminStats!['deductedFromCompanyCount'] ?? 0;
        _totalDelegatesCount = _cachedAdminStats!['totalDelegatesCount'] ?? 0;
        _totalFeedbacksCount = _cachedAdminStats!['totalFeedbacksCount'] ?? 0;
        _pendingFeedbacksCount =
            _cachedAdminStats!['pendingFeedbacksCount'] ?? 0;
        _inProgressFeedbacksCount =
            _cachedAdminStats!['inProgressFeedbacksCount'] ?? 0;
        _resolvedFeedbacksCount =
            _cachedAdminStats!['resolvedFeedbacksCount'] ?? 0;
        _recentFeedbacks = List<FeedbackModel>.from(
          _cachedAdminStats!['recentFeedbacks'] ?? [],
        );
        _isLoading = false;
      }
    }
  }

  Future<void> _loadStats({bool isPullToRefresh = false}) async {
    final isSupport = widget.delegate.role == UserRole.technicalSupport;
    if (isPullToRefresh) {
      unawaited(_refreshPendingDelegateRequestsCount());
    }

    // If we already have fresh cached data and it's not a manual pull-to-refresh, don't show loading spinner
    final cacheTime = isSupport
        ? _cachedSupportStatsTime
        : _cachedAdminStatsTime;
    final hasCache = isSupport
        ? (_cachedSupportStats != null)
        : (_cachedAdminStats != null);
    final isCacheFresh =
        cacheTime != null && DateTime.now().difference(cacheTime).inMinutes < 5;

    // A retry after an error always reloads, even with a fresh cache.
    if (hasCache && isCacheFresh && !isPullToRefresh && !_statsLoadFailed) {
      return;
    }

    if (_statsLoadFailed || (!hasCache && !isPullToRefresh)) {
      setState(() {
        _isLoading = true;
        _statsLoadFailed = false;
      });
    }

    try {
      final firestore = _db;

      if (isSupport) {
        // Fast Technical Support path: Fetch ONLY feedback stats and top 4 recent items
        final totalCountQuery = await firestore
            .collection('feedbacks')
            .count()
            .get();
        final pendingCountQuery = await firestore
            .collection('feedbacks')
            .where('status', isEqualTo: 'pending')
            .count()
            .get();
        final inProgressCountQuery = await firestore
            .collection('feedbacks')
            .where('status', whereIn: ['inProgress', 'in_progress', 'reviewed'])
            .count()
            .get();
        final resolvedCountQuery = await firestore
            .collection('feedbacks')
            .where('status', isEqualTo: 'resolved')
            .count()
            .get();

        final recentSnap = await firestore
            .collection('feedbacks')
            .orderBy('createdAt', descending: true)
            .limit(4)
            .get();

        final recentFeedbacks = recentSnap.docs
            .map((doc) => FeedbackModel.fromJson(doc.data(), doc.id))
            .toList();

        final totalCount = totalCountQuery.count ?? 0;
        final pendingCount = pendingCountQuery.count ?? 0;
        final inProgressCount = inProgressCountQuery.count ?? 0;
        final resolvedCount = resolvedCountQuery.count ?? 0;

        _cachedSupportStats = {
          'totalFeedbacksCount': totalCount,
          'pendingFeedbacksCount': pendingCount,
          'inProgressFeedbacksCount': inProgressCount,
          'resolvedFeedbacksCount': resolvedCount,
          'recentFeedbacks': recentFeedbacks,
        };
        _cachedSupportStatsTime = DateTime.now();

        if (mounted) {
          setState(() {
            _totalFeedbacksCount = totalCount;
            _pendingFeedbacksCount = pendingCount;
            _inProgressFeedbacksCount = inProgressCount;
            _resolvedFeedbacksCount = resolvedCount;
            _recentFeedbacks = recentFeedbacks;
            _isLoading = false;
          });
        }
        return;
      }

      // Super Admin Path
      final orgUID = widget.delegate.organizationUID;

      // 1. Feedbacks statistics (fast count)
      int totalFeedbacksCount = 0;
      int pendingFeedbacksCount = 0;
      int inProgressFeedbacksCount = 0;
      int resolvedFeedbacksCount = 0;
      List<FeedbackModel> recentFeedbacks = [];

      try {
        final totalCountQuery = await firestore
            .collection('feedbacks')
            .count()
            .get();
        final pendingCountQuery = await firestore
            .collection('feedbacks')
            .where('status', isEqualTo: 'pending')
            .count()
            .get();
        final inProgressCountQuery = await firestore
            .collection('feedbacks')
            .where('status', whereIn: ['inProgress', 'in_progress', 'reviewed'])
            .count()
            .get();
        final resolvedCountQuery = await firestore
            .collection('feedbacks')
            .where('status', isEqualTo: 'resolved')
            .count()
            .get();

        final recentSnap = await firestore
            .collection('feedbacks')
            .orderBy('createdAt', descending: true)
            .limit(4)
            .get();

        totalFeedbacksCount = totalCountQuery.count ?? 0;
        pendingFeedbacksCount = pendingCountQuery.count ?? 0;
        inProgressFeedbacksCount = inProgressCountQuery.count ?? 0;
        resolvedFeedbacksCount = resolvedCountQuery.count ?? 0;
        recentFeedbacks = recentSnap.docs
            .map((doc) => FeedbackModel.fromJson(doc.data(), doc.id))
            .toList();
      } catch (_) {}

      // 2. If pull to refresh, refresh delegates explicitly
      if (isPullToRefresh) {
        _applyDelegateStats(
          await loadSuperAdminDelegateStats(firestore, orgUID),
        );
      }

      _cachedAdminStats = {
        ...?_cachedAdminStats,
        'totalFeedbacksCount': totalFeedbacksCount,
        'pendingFeedbacksCount': pendingFeedbacksCount,
        'inProgressFeedbacksCount': inProgressFeedbacksCount,
        'resolvedFeedbacksCount': resolvedFeedbacksCount,
        'recentFeedbacks': recentFeedbacks,
      };
      _cachedAdminStatsTime = DateTime.now();

      if (mounted) {
        setState(() {
          _totalFeedbacksCount = totalFeedbacksCount;
          _pendingFeedbacksCount = pendingFeedbacksCount;
          _inProgressFeedbacksCount = inProgressFeedbacksCount;
          _resolvedFeedbacksCount = resolvedFeedbacksCount;
          _recentFeedbacks = recentFeedbacks;
          _isLoading = false;
        });
      }
    } catch (e, st) {
      // TAS-994: the raw exception goes to the log, never to the screen.
      developer.log(
        'Super admin dashboard stats failed to load',
        name: 'SuperAdminDashboard',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        setState(() {
          _statsLoadFailed = true;
          _isLoading = false;
        });
      }
    }
  }

  void _openAdminFeedbacks(BuildContext context) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => BlocProvider(
              create: (_) => di.sl<AdminFeedbackBloc>(),
              child: const AdminFeedbacksScreen(),
            ),
          ),
        )
        .then((_) => _loadStats());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_statsLoadFailed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 64,
                color: colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(
                AppLocalizations.of(context)!.sadStatsLoadFailed,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _loadStats,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(AppLocalizations.of(context)!.retry),
              ),
            ],
          ),
        ),
      );
    }

    if (widget.delegate.role == UserRole.technicalSupport) {
      return _buildTechnicalSupportDashboard(context, theme, colorScheme);
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final statAspectRatio = screenWidth < 360
        ? 1.0
        : (screenWidth < 400 ? 1.15 : 1.25);
    final actionAspectRatio = screenWidth < 360
        ? 1.9
        : (screenWidth < 400 ? 2.1 : 2.35);

    return RefreshIndicator(
      onRefresh: () => _loadStats(isPullToRefresh: true),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Welcome Header Card (M3 Tonal Container)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.18),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        AppLocalizations.of(
                          context,
                        )!.sadWelcome(widget.delegate.firstName),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Builder(
                      builder: (context) {
                        final photoUrl =
                            widget.delegate.personalPhotoUrl ??
                            (widget.delegate.documents
                                .where(
                                  (d) =>
                                      d.documentKey ==
                                          DocumentKey.personalPhoto &&
                                      d.displayUrl.isNotEmpty,
                                )
                                .firstOrNull
                                ?.displayUrl) ??
                            _auth.currentUser?.photoURL;

                        return Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colorScheme.primary.withValues(alpha: 0.3),
                              width: 2,
                            ),
                          ),
                          child: AppAvatar(
                            imageUrl: photoUrl,
                            fallbackText: widget.delegate.firstName,
                            radius: 22,
                            backgroundColor: colorScheme.primaryContainer,
                            foregroundColor: colorScheme.onPrimaryContainer,
                            fallbackIcon: Icons.admin_panel_settings_rounded,
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  AppLocalizations.of(context)!.sadReceiptsIntro,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Statistics Header Title & Live Count Chip
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.receipt_long_rounded,
                    color: colorScheme.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocalizations.of(context)!.sadReceiptsStatsTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      AppLocalizations.of(
                        context,
                      )!.sadDelegatesCount(_totalDelegatesCount),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Stats Grid Layout - Dedicated to electronicPaymentReceipt (Responsive & Single-Seed M3)
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: statAspectRatio,
            children: [
              _buildStatCard(
                title: AppLocalizations.of(context)!.sadUploadedWithPhoto,
                value: _electronicWithImageCount.toString(),
                subtitle: AppLocalizations.of(context)!.sadUploadedWithPhotoSub,
                icon: Icons.photo_library_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SuperAdminPaymentReceiptsReportScreen(
                        delegate: widget.delegate,
                      ),
                    ),
                  );
                },
              ),
              _buildStatCard(
                title: AppLocalizations.of(context)!.sadEmptyPending,
                value: _electronicEmptyCount.toString(),
                subtitle: AppLocalizations.of(context)!.sadEmptyPendingSub,
                icon: Icons.hourglass_empty_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SuperAdminPaymentReceiptsReportScreen(
                        delegate: widget.delegate,
                      ),
                    ),
                  );
                },
              ),
              _buildStatCard(
                title: AppLocalizations.of(context)!.sadApprovedReceipts,
                value: _electronicApprovedCount.toString(),
                subtitle: AppLocalizations.of(context)!.sadApprovedReceiptsSub,
                icon: Icons.verified_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SuperAdminPaymentReceiptsReportScreen(
                        delegate: widget.delegate,
                      ),
                    ),
                  );
                },
              ),
              _buildStatCard(
                title: AppLocalizations.of(context)!.sadCompanyDeduction,
                value: _deductedFromCompanyCount.toString(),
                subtitle: AppLocalizations.of(context)!.sadCompanyDeductionSub,
                icon: Icons.account_balance_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SuperAdminPaymentReceiptsReportScreen(
                        delegate: widget.delegate,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Quick Actions section
          Row(
            children: [
              Icon(Icons.bolt_rounded, color: colorScheme.primary, size: 22),
              const SizedBox(width: 8),
              Text(
                AppLocalizations.of(context)!.sadQuickActions,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Grid of Quick Action Buttons (Responsive & Single-Seed M3)
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: actionAspectRatio,
            children: [
              _buildActionButton(
                label: AppLocalizations.of(
                  context,
                )!.sadDelegateSubscriptionRequests,
                icon: Icons.how_to_reg_rounded,
                badgeCount: _pendingDelegateRequestsCount,
                onTap: () {
                  Navigator.of(context)
                      .push(
                        MaterialPageRoute(
                          builder: (_) => DelegateSubscriptionRequestsPage(
                            currentAdmin: widget.delegate,
                          ),
                        ),
                      )
                      .then((_) => _refreshPendingDelegateRequestsCount());
                },
              ),
              // TAS-979: the only mobile entry to company search / details.
              _buildActionButton(
                key: const Key('super_admin_company_search'),
                label: AppLocalizations.of(context)!.searchCompanies,
                icon: Icons.search_rounded,
                onTap: () => context.push('/admin/company-search'),
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadReceiptsReport,
                icon: Icons.receipt_long_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SuperAdminPaymentReceiptsReportScreen(
                        delegate: widget.delegate,
                      ),
                    ),
                  );
                },
              ),
              _buildActionButton(
                label: AppLocalizations.of(
                  context,
                )!.sadSubscriptionsFinancialReport,
                icon: Icons.payments_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          SuperAdminSubscriptionFinancialReportScreen(
                            adminDelegate: widget.delegate,
                          ),
                    ),
                  );
                },
              ),
              // TAS-711: «يخصم من الشركة» balances and «تم التحصيل».
              _buildActionButton(
                label: AppLocalizations.of(context)!.dsrCompanyBillingTooltip,
                icon: Icons.account_balance_wallet_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const CompanyBillingPage(),
                    ),
                  );
                },
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadPhotosAndPermissions,
                icon: Icons.photo_library_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SuperAdminPhotosAndPermissionsScreen(
                        delegate: widget.delegate,
                      ),
                    ),
                  );
                },
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadAddBranch,
                icon: Icons.add_location_alt_rounded,
                onTap: widget.onNavigateToAddBranch,
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadCreateAdmin,
                icon: Icons.admin_panel_settings_rounded,
                onTap: widget.onNavigateToCreateAdmin,
              ),
              // TAS-50: only a super-admin edits the shared catalog.
              if (widget.delegate.role == UserRole.superAdmin)
                _buildActionButton(
                  label: AppLocalizations.of(context)!.sadFinesSettings,
                  icon: Icons.gavel_rounded,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PenaltyRulesSettingsPage(
                          adminDelegate: widget.delegate,
                        ),
                      ),
                    );
                  },
                ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadWalletsAndDues,
                icon: Icons.account_balance_wallet_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SuperAdminWalletsScreen(
                        adminDelegate: widget.delegate,
                      ),
                    ),
                  );
                },
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadManagersAndSupport,
                icon: Icons.manage_accounts_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ManageAdminsScreen(),
                    ),
                  );
                },
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadPrivateLabelPermissions,
                icon: Icons.sell_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SuperAdminPrivateLabelPermissionsScreen(
                        adminDelegate: widget.delegate,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTechnicalSupportDashboard(
    BuildContext context,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final dateFormat = DateFormat('yyyy/MM/dd HH:mm');

    return RefreshIndicator(
      onRefresh: () => _loadStats(isPullToRefresh: true),
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Welcome Header Card (M3 Tonal Container)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.18),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        AppLocalizations.of(
                          context,
                        )!.sadWelcome(widget.delegate.firstName),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Builder(
                      builder: (context) {
                        final photoUrl =
                            widget.delegate.personalPhotoUrl ??
                            (widget.delegate.documents
                                .where(
                                  (d) =>
                                      d.documentKey ==
                                          DocumentKey.personalPhoto &&
                                      d.displayUrl.isNotEmpty,
                                )
                                .firstOrNull
                                ?.displayUrl) ??
                            _auth.currentUser?.photoURL;

                        return Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colorScheme.primary.withValues(alpha: 0.3),
                              width: 2,
                            ),
                          ),
                          child: AppAvatar(
                            imageUrl: photoUrl,
                            fallbackText: widget.delegate.firstName,
                            radius: 24,
                            backgroundColor: colorScheme.primary.withValues(
                              alpha: 0.15,
                            ),
                            foregroundColor: colorScheme.primary,
                            fallbackIcon: Icons.support_agent_rounded,
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context)!.sadFeedbackIntro,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),

          // Statistics Header Title
          Row(
            children: [
              Icon(
                Icons.mark_chat_unread_rounded,
                color: colorScheme.primary,
                size: 22,
              ),
              const SizedBox(width: 8),
              Text(
                AppLocalizations.of(context)!.sadFeedbackStatsTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Stats Grid Layout
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: MediaQuery.of(context).size.width < 360
                ? 1.0
                : (MediaQuery.of(context).size.width < 400 ? 1.15 : 1.25),
            children: [
              _buildStatCard(
                title: AppLocalizations.of(context)!.sadTotalSuggestions,
                value: _totalFeedbacksCount.toString(),
                subtitle: AppLocalizations.of(context)!.sadTotalSuggestionsSub,
                icon: Icons.feedback_rounded,
                onTap: () => _openAdminFeedbacks(context),
              ),
              _buildStatCard(
                title: AppLocalizations.of(context)!.sadUnderReview,
                value: _pendingFeedbacksCount.toString(),
                subtitle: AppLocalizations.of(context)!.sadUnderReviewSub,
                icon: Icons.pending_actions_rounded,
                onTap: () => _openAdminFeedbacks(context),
              ),
              _buildStatCard(
                title: AppLocalizations.of(context)!.sadInProgress,
                value: _inProgressFeedbacksCount.toString(),
                subtitle: AppLocalizations.of(context)!.sadInProgressSub,
                icon: Icons.work_history_rounded,
                onTap: () => _openAdminFeedbacks(context),
              ),
              _buildStatCard(
                title: AppLocalizations.of(context)!.sadResolved,
                value: _resolvedFeedbacksCount.toString(),
                subtitle: AppLocalizations.of(context)!.sadResolvedSub,
                icon: Icons.check_circle_rounded,
                onTap: () => _openAdminFeedbacks(context),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Quick Actions section
          Row(
            children: [
              Icon(Icons.bolt_rounded, color: colorScheme.primary, size: 22),
              const SizedBox(width: 8),
              Text(
                AppLocalizations.of(context)!.sadQuickActions,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Grid of Quick Action Buttons
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: MediaQuery.of(context).size.width < 360
                ? 1.9
                : (MediaQuery.of(context).size.width < 400 ? 2.1 : 2.35),
            children: [
              _buildActionButton(
                label: AppLocalizations.of(
                  context,
                )!.sadDelegateSubscriptionRequests,
                icon: Icons.how_to_reg_rounded,
                badgeCount: _pendingDelegateRequestsCount,
                onTap: () {
                  Navigator.of(context)
                      .push(
                        MaterialPageRoute(
                          builder: (_) => DelegateSubscriptionRequestsPage(
                            currentAdmin: widget.delegate,
                          ),
                        ),
                      )
                      .then((_) => _refreshPendingDelegateRequestsCount());
                },
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadDelegateSessions,
                icon: Icons.sync_lock_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SuperAdminSessionControlScreen(
                        adminDelegate: widget.delegate,
                      ),
                    ),
                  );
                },
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadManageSuggestions,
                icon: Icons.feedback_rounded,
                onTap: () => _openAdminFeedbacks(context),
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadFakeDetection,
                icon: Icons.security_rounded,
                onTap:
                    widget.onNavigateToAntiFraud ??
                    () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AntiFraudAuditScreen(
                            delegate: widget.delegate,
                            showAppBar: true,
                          ),
                        ),
                      );
                    },
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadBroadcastNotifications,
                icon: Icons.campaign_rounded,
                onTap:
                    widget.onNavigateToSendNotification ??
                    () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SendNotificationScreen(
                            senderDelegate: widget.delegate,
                          ),
                        ),
                      );
                    },
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadCreateAdmin,
                icon: Icons.admin_panel_settings_rounded,
                onTap: widget.onNavigateToCreateAdmin,
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadMarketingManagement,
                icon: Icons.campaign_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ManageMarketingScreen(),
                    ),
                  );
                },
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadAddBranch,
                icon: Icons.add_location_alt_rounded,
                onTap: widget.onNavigateToAddBranch,
              ),
              _buildActionButton(
                label: AppLocalizations.of(context)!.sadFinesLog,
                icon: Icons.receipt_long_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => BlocProvider(
                        create: (_) => di.sl<PenaltyBloc>(),
                        child: AdminPenaltiesListPage(
                          adminDelegate: widget.delegate,
                        ),
                      ),
                    ),
                  );
                },
              ),
              // TAS-50: only a super-admin edits the shared catalog.
              if (widget.delegate.role == UserRole.superAdmin)
                _buildActionButton(
                  label: AppLocalizations.of(context)!.sadFinesSettings,
                  icon: Icons.gavel_rounded,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PenaltyRulesSettingsPage(
                          adminDelegate: widget.delegate,
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 28),

          // Recent Feedbacks section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.history_rounded,
                    color: colorScheme.primary,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocalizations.of(context)!.sadLatestFeedback,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              TextButton(
                onPressed: () => _openAdminFeedbacks(context),
                child: Text(AppLocalizations.of(context)!.sadViewAll),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (_recentFeedbacks.isEmpty)
            Card(
              elevation: 0,
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Center(
                  child: Text(
                    AppLocalizations.of(context)!.sadNoFeedback,
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
            )
          else
            ..._recentFeedbacks.map((f) {
              final isArabic =
                  Localizations.localeOf(context).languageCode == 'ar';
              final statusColor = _getFeedbackStatusColor(
                colorScheme,
                f.status,
              );
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                elevation: 0,
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.35,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: InkWell(
                  onTap: () => _openAdminFeedbacks(context),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.primaryContainer.withValues(
                                  alpha: 0.6,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                // TAS-994: the label follows the app language.
                                f.type.getLabel(isArabic),
                                style: TextStyle(
                                  color: colorScheme.onPrimaryContainer,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: statusColor.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                f.status.getLabel(isArabic),
                                style: TextStyle(
                                  color: statusColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          f.userName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          f.content,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          dateFormat.format(f.createdAt),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Color _getFeedbackStatusColor(
    ColorScheme colorScheme,
    FeedbackStatus status,
  ) {
    switch (status) {
      case FeedbackStatus.pending:
        return colorScheme.tertiary;
      case FeedbackStatus.reviewed:
        return colorScheme.primary;
      case FeedbackStatus.inProgress:
        return colorScheme.secondary;
      case FeedbackStatus.resolved:
        return colorScheme.primary;
      case FeedbackStatus.rejected:
        return colorScheme.error;
    }
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    VoidCallback? onTap,
    Color? tonalColor,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final iconBgColor =
        tonalColor?.withValues(alpha: 0.12) ??
        colorScheme.primaryContainer.withValues(alpha: 0.6);
    final iconColor = tonalColor ?? colorScheme.primary;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: iconBgColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: iconColor, size: 20),
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 13,
                    color: colorScheme.outline.withValues(alpha: 0.7),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                value,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                  color: colorScheme.onSurface,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10.5,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    Key? key,
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
    int? badgeCount,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      key: key,
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Badge(
                isLabelVisible: (badgeCount != null && badgeCount > 0),
                label: Text('$badgeCount'),
                backgroundColor: colorScheme.error,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: colorScheme.primary, size: 18),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
