import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/inbox_controller.dart';
import '../../state/settings_controller.dart';
import '../navigation.dart';
import '../screens/blocked_apps_screen.dart';
import 'common.dart';

/// The manual "Study mode" switch plus what blocking is doing right now.
class StudyModeCard extends StatelessWidget {
  const StudyModeCard({super.key, this.showSetup = true});

  /// Whether to show a "Set up" card when notification access is missing.
  final bool showSetup;

  @override
  Widget build(BuildContext context) {
    final inbox = context.watch<InboxController>();
    final status = inbox.status;
    final autoBlock =
        context.select<SettingsController, bool>((s) => s.value.blockDuringFocus);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (!status.accessGranted) {
      if (!showSetup) return const SizedBox.shrink();
      return Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.notifications_paused_outlined,
                      color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Block distracting notifications',
                        style: theme.textTheme.titleMedium),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Choose apps whose notifications are hidden while you study. '
                'It needs Android\'s "Notification access".',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => context
                      .read<AppNavigation>()
                      .showInbox(InboxView.phone),
                  child: const Text('Set up'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final blocked = status.blocked.length;
    final held = status.heldCount;
    final String subtitle;
    if (blocked == 0) {
      subtitle = 'No apps are blocked yet. Choose some first.';
    } else if (status.studyMode) {
      subtitle = 'On · blocking ${plural(blocked, 'app')}';
    } else if (status.blockingNow) {
      subtitle = 'Focus is blocking ${plural(blocked, 'app')} right now';
    } else if (autoBlock) {
      subtitle = 'Off · ${plural(blocked, 'app')} will be blocked during focus';
    } else {
      subtitle = 'Off · switch on to block ${plural(blocked, 'app')}';
    }

    return Card(
      // A calm tint (not a saturated block) shows that blocking is active.
      color: status.blockingNow
          ? Color.alphaBlend(
              scheme.primary.withValues(alpha: 0.12), scheme.surfaceContainerLow)
          : null,
      child: Column(
        children: [
          SwitchListTile(
            secondary: Icon(
              status.blockingNow
                  ? Icons.notifications_off
                  : Icons.notifications_off_outlined,
              color: status.blockingNow ? scheme.primary : null,
            ),
            title: const Text('Study mode'),
            subtitle: Text(subtitle),
            value: status.studyMode,
            onChanged: (on) => inbox.setStudyMode(on),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
            // Side by side when they fit, stacked on narrow screens or with
            // large text.
            child: OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              overflowAlignment: OverflowBarAlignment.start,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.block, size: 18),
                  label: Text(blocked == 0
                      ? 'Choose apps'
                      : 'Blocked apps ($blocked)'),
                  onPressed: () =>
                      Navigator.of(context).push(BlockedAppsScreen.route()),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.inbox_outlined, size: 18),
                  label: Text('Held ($held)'),
                  onPressed: () => context
                      .read<AppNavigation>()
                      .showInbox(InboxView.held),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
