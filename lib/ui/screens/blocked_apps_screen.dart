import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/phone.dart';
import '../../state/inbox_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';

/// Every app with a switch: blocked apps' notifications are held while
/// focus runs (if enabled) and while Study mode is on.
class BlockedAppsScreen extends StatefulWidget {
  const BlockedAppsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const BlockedAppsScreen());

  @override
  State<BlockedAppsScreen> createState() => _BlockedAppsScreenState();
}

class _BlockedAppsScreenState extends State<BlockedAppsScreen> {
  String _query = '';

  @override
  void initState() {
    super.initState();
    context.read<InboxController>().loadApps();
  }

  @override
  Widget build(BuildContext context) {
    final inbox = context.watch<InboxController>();
    final autoBlock =
        context.select<SettingsController, bool>((s) => s.value.blockDuringFocus);
    final theme = Theme.of(context);
    final blocked = inbox.status.blocked;

    // Launcher apps, plus blocked apps without a launcher icon (blocked from
    // the inbox), named from their notifications where possible.
    final apps = [...?inbox.apps];
    final known = {for (final a in apps) a.packageName};
    final names = {
      for (final n in [...inbox.active, ...inbox.held]) n.packageName: n.appName,
    };
    for (final pkg in blocked) {
      if (!known.contains(pkg)) {
        apps.add(AppInfo(packageName: pkg, name: names[pkg] ?? pkg));
      }
    }
    final q = _query.toLowerCase();
    final shown = apps
        .where((a) =>
            q.isEmpty ||
            a.name.toLowerCase().contains(q) ||
            a.packageName.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Blocked apps'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) {
              final shownPkgs = {for (final a in shown) a.packageName};
              if (v == 'block') {
                inbox.setBlockedSet({...blocked, ...shownPkgs});
              } else {
                inbox.setBlockedSet(blocked.difference(shownPkgs));
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'block',
                child: Text(_query.isEmpty ? 'Block all' : 'Block all shown'),
              ),
              PopupMenuItem(
                value: 'unblock',
                child: Text(_query.isEmpty ? 'Unblock all' : 'Unblock all shown'),
              ),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SearchBar(
              hintText: 'Search apps',
              leading: const Icon(Icons.search),
              elevation: const WidgetStatePropertyAll(0),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              '${plural(blocked.length, 'app')} blocked. Their notifications are '
              'hidden ${autoBlock ? 'during focus and ' : ''}while Study mode is '
              'on, and wait for you in Held. Calls still ring.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: inbox.loadingApps && inbox.apps == null
                ? const Center(child: CircularProgressIndicator())
                : shown.isEmpty
                    ? const EmptyState(
                        icon: Icons.search_off,
                        title: 'No apps found',
                        message: 'Try another name.',
                      )
                    : ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (context, i) {
                          final app = shown[i];
                          final isBlocked = blocked.contains(app.packageName);
                          return SwitchListTile(
                            secondary: AppIcon(
                                packageName: app.packageName, name: app.name),
                            title: Text(app.name),
                            subtitle: Text(
                              app.packageName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                            value: isBlocked,
                            onChanged: (v) =>
                                inbox.setBlocked(app.packageName, v),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
