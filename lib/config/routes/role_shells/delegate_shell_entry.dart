// Deferred on web (TAS-528): the delegate / promoter home.
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/config/routes/role_shells/role_dependencies.dart';
import 'package:delegate_app/features/consent/employee_consent_screen.dart';
import 'package:delegate_app/features/home/presentation/pages/main_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

void initDependencies() => initRoleDependencies();

/// TAS-850: the delegate sees «خصوصيتك في العمل» before the home until
/// boxes 1 and 3 of the current consent version are given.
Widget buildDelegateHome({Key? key, required Delegate delegate}) =>
    EmployeeConsentGateView(
      key: key,
      delegate: delegate,
      child: MainScreen(delegate: delegate),
    );
