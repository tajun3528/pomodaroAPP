import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatting.dart';
import '../../models/phone.dart';
import '../../state/inbox_controller.dart';
import '../navigation.dart';
import '../widgets/common.dart';
import '../widgets/study_mode_card.dart';
import 'blocked_apps_screen.dart';

class InboxScreen extends StatelessWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final inbox = context.watch<InboxController>();
    final nav = context.watch<AppNavigation>();
    final view = nav.inboxView;
    final held = view == InboxView.held;
    final items = held ? inbox.held : inbox.active;
    final canClear = held ? items.isNotEmpty : items.any((n) => n.clearable);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            tooltip: 'Blocked apps',
            icon: const Icon(Icons.block),
            onPressed: () => Navigator.of(context).push(BlockedAppsScreen.route()),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: inbox.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            if (!inbox.status.accessGranted) ...[
              const AccessSetupCard(),
              const SizedBox(height: 12),
            ] else ...[
              const StudyModeCard(showSetup: false),
              const SizedBox(height: 16),
            ],
            SegmentedButton<InboxView>(
              segments: [
                ButtonSegment(
                  value: InboxView.phone,
                  icon: const Icon(Icons.phone_android),
                  label: Text('On phone (${inbox.active.length})'),
                ),
                ButtonSegment(
                  value: InboxView.held,
                  icon: const Icon(Icons.inbox_outlined),
                  label: Text('Held (${inbox.held.length})'),
                ),
              ],
              selected: {view},
              onSelectionChanged: (s) => nav.setInboxView(s.first),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    held
                        ? 'Hidden while you studied. Tap to open, swipe to delete.'
                        : 'Tap to open, swipe to dismiss. Long-press for more.',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
                if (canClear)
                  TextButton(
                    onPressed: () => _clearAll(context, held),
                    child: const Text('Clear all'),
                  ),
              ],
            ),
            if (items.isEmpty)
              EmptyState(
                icon: held ? Icons.inbox_outlined : Icons.notifications_none,
                title: held ? 'Nothing held' : 'No notifications',
                message: held
                    ? 'Notifications from blocked apps that arrive while you '
                        'study will wait here.'
                    : inbox.status.accessGranted
                        ? 'Notifications on your phone will show up here.'
                        : 'Allow notification access to see them here.',
              )
            else
              Card(
                child: Column(
                  children: [
                    for (final (i, n) in items.indexed) ...[
                      if (i > 0) const Divider(height: 1, indent: 72),
                      _NotificationTile(notification: n, held: held),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _clearAll(BuildContext context, bool held) async {
    final inbox = context.read<InboxController>();
    final ok = await confirm(
      context,
      title: held ? 'Delete all held notifications?' : 'Dismiss all notifications?',
      message: held
          ? 'They are removed from this list.'
          : 'They are removed from your phone\'s notification shade.',
      action: held ? 'Delete all' : 'Dismiss all',
      destructive: true,
    );
    if (!ok) return;
    held ? await inbox.clearHeld() : await inbox.dismissAll();
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.notification, required this.held});

  final PhoneNotification notification;
  final bool held;

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final inbox = context.read<InboxController>();
    final theme = Theme.of(context);
    final blocked = context.select<InboxController, bool>(
        (c) => c.isBlocked(n.packageName));
    final canDismiss = held || n.clearable;

    final tile = ListTile(
      leading: AppIcon(packageName: n.packageName, name: n.appName),
      title: Text(
        n.title.isEmpty ? n.appName : n.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (n.text.isNotEmpty)
            Text(n.text, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(
            '${n.appName} · ${formatWhen(n.postedAt, DateTime.now())}',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
      trailing: blocked
          ? Tooltip(
              message: 'Blocked app',
              child: Icon(Icons.block, size: 18, color: theme.colorScheme.outline),
            )
          : null,
      onTap: () => _open(context),
      onLongPress: () => _actions(context, blocked),
    );

    if (!canDismiss) return tile;
    return Dismissible(
      key: ValueKey('${held ? 'h' : 'a'}${n.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: theme.colorScheme.errorContainer,
        child: Icon(held ? Icons.delete_outline : Icons.clear,
            color: theme.colorScheme.onErrorContainer),
      ),
      onDismissed: (_) => held ? inbox.deleteHeld(n) : inbox.dismiss(n),
      child: tile,
    );
  }

  Future<void> _open(BuildContext context) async {
    final inbox = context.read<InboxController>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = held
        ? await inbox.openHeld(notification)
        : await inbox.openActive(notification);
    if (!ok) {
      messenger.showSnackBar(
          const SnackBar(content: Text('This notification can\'t be opened.')));
    }
  }

  void _actions(BuildContext context, bool blocked) {
    final n = notification;
    final inbox = context.read<InboxController>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: AppIcon(packageName: n.packageName, name: n.appName, size: 32),
              title: Text(n.appName),
              subtitle: Text(n.packageName),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.open_in_new),
              title: const Text('Open'),
              onTap: () {
                Navigator.pop(sheet);
                _open(context);
              },
            ),
            if (held || n.clearable)
              ListTile(
                leading: Icon(held ? Icons.delete_outline : Icons.clear),
                title: Text(held ? 'Delete' : 'Dismiss'),
                onTap: () {
                  Navigator.pop(sheet);
                  held ? inbox.deleteHeld(n) : inbox.dismiss(n);
                },
              ),
            ListTile(
              leading: Icon(blocked ? Icons.check_circle_outline : Icons.block),
              title: Text(blocked
                  ? 'Unblock ${n.appName}'
                  : 'Block ${n.appName} while studying'),
              onTap: () {
                Navigator.pop(sheet);
                inbox.setBlocked(n.packageName, !blocked);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Explains and opens Android's "Notification access" setting.
class AccessSetupCard extends StatelessWidget {
  const AccessSetupCard({super.key});

  @override
  Widget build(BuildContext context) {
    final inbox = context.read<InboxController>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final steps = [
      'Tap Open settings.',
      'Find Study Pomodoro and switch it on.',
      'Come back here.',
    ];
    return Card(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.notifications_active_outlined,
                    color: scheme.onSecondaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Allow notification access',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(color: scheme.onSecondaryContainer)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'To show your notifications here and hold back the ones from '
              'apps you block, Android needs "Notification access" for this app. '
              'Everything stays on your phone.',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSecondaryContainer),
            ),
            const SizedBox(height: 8),
            for (final (i, step) in steps.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('${i + 1}. $step',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSecondaryContainer)),
              ),
            const SizedBox(height: 12),
            Text(
              'Switch greyed out? Open App info, tap the ⋮ menu, choose '
              '"Allow restricted settings", then try again.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSecondaryContainer),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: inbox.openAccessSettings,
                  child: const Text('Open settings'),
                ),
                OutlinedButton(
                  onPressed: inbox.openAppInfo,
                  child: const Text('App info'),
                ),
                TextButton(
                  onPressed: inbox.refresh,
                  child: const Text('Check again'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
