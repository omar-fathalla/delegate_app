import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

/// The supervisor card on the delegate home.
///
/// TAS-524 (user decision 2026-12-07, «أيوه، رقم المشرف»): the delegate's
/// company contact is the supervisor's number only, never the phone on the
/// company doc. When the supervisor has no number the card says so
/// («لا يوجد رقم») and shows no call / WhatsApp buttons.
class SupervisorContactCard extends StatelessWidget {
  const SupervisorContactCard({
    super.key,
    required this.displayName,
    required this.subtitle,
    required this.phone,
    required this.onCall,
    required this.onWhatsApp,
  });

  final String displayName;
  final String subtitle;

  /// The supervisor's number ('' when there is none).
  final String phone;
  final ValueChanged<String> onCall;
  final ValueChanged<String> onWhatsApp;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context)!;
    final number = phone.trim();

    return Card.filled(
      margin: const EdgeInsetsDirectional.only(bottom: TashilSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(TashilSpacing.lg),
        child: Row(
          children: [
            // TAS-384: primary fill, readable on the filled card.
            CircleAvatar(
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              child: const Icon(Symbols.person_rounded),
            ),
            const SizedBox(width: TashilSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: TashilSpacing.xs),
                  Text(
                    subtitle,
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: TashilSpacing.xs),
                  if (number.isNotEmpty)
                    Text(
                      number,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.start,
                    )
                  else
                    Text(
                      l10n.supervisorNoPhone,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (number.isNotEmpty) ...[
              // TAS-384: icons on cards are primary with onPrimary.
              IconButton.filled(
                onPressed: () => onCall(number),
                icon: const Icon(Symbols.phone_rounded),
                tooltip: l10n.callAction,
              ),
              const SizedBox(width: TashilSpacing.sm),
              // TAS-384: icons on cards are primary with onPrimary.
              IconButton.filled(
                onPressed: () => onWhatsApp(number),
                icon: const Icon(Symbols.chat_rounded),
                tooltip: l10n.whatsapp,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
