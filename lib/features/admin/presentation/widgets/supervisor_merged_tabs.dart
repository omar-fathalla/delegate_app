import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1129: pieces shared by the company supervisor's two merged screens
/// («الطلبات» and «طلبات فك وربط الأجهزة»).

/// Large text: the tabs scroll at full width instead of cutting the labels.
bool supervisorTabsScroll(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.15;

/// A [Tab] with its pending count after the label; no badge at 0. On a narrow
/// phone the label shrinks a little and is never cut.
class SupervisorCountTab extends StatelessWidget {
  const SupervisorCountTab({super.key, required this.label, this.count});

  final String label;
  final ValueListenable<int>? count;

  @override
  Widget build(BuildContext context) {
    final count = this.count;
    final text = Text(label, maxLines: 1);
    return Tab(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: count == null
            ? text
            : ValueListenableBuilder<int>(
                valueListenable: count,
                builder: (context, n, _) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    text,
                    if (n > 0) ...[
                      const SizedBox(width: TashilSpacing.sm),
                      Badge(label: Text(Bidi.ltr('$n'))),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

/// Keeps a visited tab's search, filter and listeners while another tab of
/// the same [TabBarView] is open. A tab never opened is never built.
class KeepAliveTab extends StatefulWidget {
  const KeepAliveTab({super.key, required this.child});

  final Widget child;

  @override
  State<KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Lets a tab of the supervisor's shell (home card, delegates banner) open
/// «الطلبات» on «اشتراكات المناديب» instead of pushing a second copy of it.
/// Absent for every other role and for pushed routes.
class SupervisorRequestsScope extends InheritedWidget {
  const SupervisorRequestsScope({
    super.key,
    required this.openSubscriptions,
    required super.child,
  });

  final VoidCallback openSubscriptions;

  static SupervisorRequestsScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SupervisorRequestsScope>();

  @override
  bool updateShouldNotify(SupervisorRequestsScope oldWidget) => false;
}
