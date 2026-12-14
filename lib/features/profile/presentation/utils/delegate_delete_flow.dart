import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:delegate_app/core/widgets/app_snack_bar.dart';
import 'package:delegate_app/features/profile/data/delete_delegate_records.dart';
import 'package:material_ui/material_ui.dart';

/// What the person saw after deleting a delegate from the profile.
enum DelegateDeleteOutcome { offline, failed, partial, deleted }

/// TAS-667: the profile delete after the confirm dialog. Moved out of
/// `_confirmAndDeleteDelegate` so its messages can be tested.
///
/// * Offline: a message, no loading dialog (a delete would wait for the
///   server and the undismissable dialog would hang).
/// * [delete] throws (step 1 failed): an error with a problem number; the
///   profile stays open.
/// * Partial ([DelegateDeleteResult.isPartial]): "deleted, but some data was
///   left" with a problem number; the profile closes with `true` so the list
///   refreshes (the delegate is gone from the chains).
/// * Full delete: success, the profile closes with `true`.
Future<DelegateDeleteOutcome> runDelegateDeleteFlow(
  BuildContext context, {
  required bool isArabic,
  required Future<bool> Function() isOnline,
  required Future<DelegateDeleteResult> Function() delete,
  void Function()? onDeleted,
}) async {
  if (!await isOnline()) {
    if (context.mounted) {
      AppSnackBar.showError(
        context,
        isArabic
            ? 'مفيش نت. اتأكد من الاتصال وجرّب تاني'
            : 'No internet. Check the connection and try again',
      );
    }
    return DelegateDeleteOutcome.offline;
  }
  if (!context.mounted) return DelegateDeleteOutcome.failed;

  // The dialog's own route, removed by handle: a blind pop() could close
  // the profile if the dialog were already gone. PopScope blocks the system
  // back button while the delete runs (barrierDismissible does not).
  final dialogNavigator = Navigator.of(context, rootNavigator: true);
  final dialog = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: false,
      child: Center(
        child: Card(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(TashilSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: TashilSpacing.lg),
                Text(
                  isArabic ? 'جاري حذف المندوب...' : 'Deleting delegate...',
                  style: Theme.of(ctx).textTheme.titleSmall,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  dialogNavigator.push(dialog);
  void closeDialog() {
    if (dialog.isActive) dialogNavigator.removeRoute(dialog);
  }

  DelegateDeleteResult result;
  try {
    result = await delete();
  } catch (e, st) {
    closeDialog();
    if (context.mounted) {
      // TAS-451: no raw error text (10.2).
      AppSnackBar.showError(
        context,
        unexpectedProblemText(e, st, 'deleteDelegate'),
      );
    }
    return DelegateDeleteOutcome.failed;
  }
  closeDialog();
  onDeleted?.call();

  final DelegateDeleteOutcome outcome;
  if (result.isPartial) {
    final first = result.failed.first;
    final code = reportProblemCode(
      first.error,
      first.stack,
      'deleteDelegate partial: '
      '${result.failed.map((f) => f.step.name).join(', ')}',
    );
    if (context.mounted) {
      AppSnackBar.showError(
        context,
        isArabic
            ? 'اتحذف المندوب، بس فيه بيانات ماتمسحتش. كلّم الدعم وقولّه الرقم $code'
            : 'The delegate was deleted, but some data was left. Contact support with number $code',
      );
    }
    outcome = DelegateDeleteOutcome.partial;
  } else {
    if (context.mounted) {
      AppSnackBar.showSuccess(
        context,
        isArabic ? 'تم حذف المندوب بنجاح' : 'Delegate deleted successfully',
      );
    }
    outcome = DelegateDeleteOutcome.deleted;
  }
  if (context.mounted) Navigator.of(context).pop(true);
  return outcome;
}
