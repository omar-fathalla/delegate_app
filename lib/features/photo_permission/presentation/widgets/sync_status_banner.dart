import 'dart:async';

import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/services/sync_manager.dart';
import 'package:delegate_app/core/widgets/app_loading_indicator.dart';
import 'package:delegate_app/injection_container.dart' as di;

class SyncStatusBanner extends StatelessWidget {
  const SyncStatusBanner({super.key});

  @override
  Widget build(BuildContext context) {
    SyncManager syncManager;
    try {
      syncManager = di.sl<SyncManager>();
    } catch (_) {
      return const SizedBox.shrink();
    }

    return ValueListenableBuilder<SyncState>(
      valueListenable: syncManager.statusNotifier,
      builder: (context, syncState, _) {
        if (syncState.pendingCount == 0 && !syncState.isSyncing) {
          return const SizedBox.shrink();
        }

        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;

        if (syncState.isSyncing) {
          final progress = syncState.totalToSync > 0
              ? syncState.syncedCount / syncState.totalToSync
              : null;

          return Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    AppLoadingIndicator(
                      size: 20,
                      color: colorScheme.primary,
                      style: AppLoadingStyle.threeArchedCircle,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        syncState.totalToSync > 0
                            ? AppLocalizations.of(context)!.syncingPhotosXofY(syncState.syncedCount, syncState.totalToSync)
                            : AppLocalizations.of(context)!.syncingRemainingPhotos,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                if (progress != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 4,
                      backgroundColor: colorScheme.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary),
                    ),
                  ),
                ],
              ],
            ),
          );
        }

        // Pending offline photos waiting for sync: the warning pair from the
        // theme (F-01), not hand-picked amber tones (TAS-805).
        final semantic = TashilSemanticColors.of(context);
        final textTheme = Theme.of(context).textTheme;
        final onWarn = semantic.onWarningContainer;
        return Container(
          margin: const EdgeInsetsDirectional.fromSTEB(
            TashilSpacing.lg,
            TashilSpacing.sm,
            TashilSpacing.lg,
            TashilSpacing.sm,
          ),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: TashilSpacing.md,
            vertical: TashilSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: semantic.warningContainer,
            borderRadius: BorderRadius.circular(TashilRadius.large),
          ),
          child: Row(
            spacing: TashilSpacing.sm,
            children: [
              Icon(Icons.cloud_off_rounded, color: onWarn, size: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  spacing: TashilSpacing.xs,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.photosSavedOnPhone(syncState.pendingCount),
                      style: textTheme.labelLarge?.copyWith(color: onWarn),
                    ),
                    Text(
                      // TAS-369: rows past the attempt limit wait for a tap.
                      syncState.failedCount > 0
                          ? AppLocalizations.of(context)!.photoSyncFailedRetry(syncState.failedCount)
                          : AppLocalizations.of(context)!.waitingToUpload,
                      style: textTheme.bodySmall?.copyWith(color: onWarn),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () {
                  // TAS-649: neither future is awaited here.
                  unawaited(syncState.failedCount > 0
                      ? syncManager.retryFailed()
                      : syncManager.requestSync());
                },
                style: FilledButton.styleFrom(
                  backgroundColor: semantic.warning,
                  foregroundColor: semantic.onWarning,
                ),
                icon: const Icon(Icons.sync_rounded),
                label: Text(AppLocalizations.of(context)!.syncNow),
              ),
            ],
          ),
        );
      },
    );
  }
}
