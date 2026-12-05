import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/timer_settings.dart';
import '../../services/timer_alerts.dart';
import '../../state/history_controller.dart';
import '../../state/inbox_controller.dart';
import '../../state/settings_controller.dart';
import '../export.dart';
import '../widgets/common.dart';
import 'blocked_apps_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  bool? _notificationsOn;
  bool? _exactAlarms;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    final alerts = context.read<TimerAlerts>();
    final on = await alerts.areEnabled();
    final exact = await alerts.canScheduleExact();
    if (mounted) {
      setState(() {
        _notificationsOn = on;
        _exactAlarms = exact;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final inbox = context.watch<InboxController>();
    final s = settings.value;
    void update(TimerSettings Function(TimerSettings s) change) =>
        settings.update(change);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const SectionHeader('Timer'),
          StepperTile(
            title: 'Focus',
            value: s.focusMinutes,
            unit: ' min',
            min: TimerSettings.focusRange.min,
            max: TimerSettings.focusRange.max,
            onChanged: (v) => update((s) => s.copyWith(focusMinutes: v)),
          ),
          StepperTile(
            title: 'Short break',
            value: s.shortBreakMinutes,
            unit: ' min',
            min: TimerSettings.shortBreakRange.min,
            max: TimerSettings.shortBreakRange.max,
            onChanged: (v) => update((s) => s.copyWith(shortBreakMinutes: v)),
          ),
          StepperTile(
            title: 'Long break',
            value: s.longBreakMinutes,
            unit: ' min',
            min: TimerSettings.longBreakRange.min,
            max: TimerSettings.longBreakRange.max,
            onChanged: (v) => update((s) => s.copyWith(longBreakMinutes: v)),
          ),
          StepperTile(
            title: 'Long break after',
            subtitle: 'Focus sessions in a set',
            value: s.longBreakEvery,
            min: TimerSettings.longBreakEveryRange.min,
            max: TimerSettings.longBreakEveryRange.max,
            onChanged: (v) => update((s) => s.copyWith(longBreakEvery: v)),
          ),
          SwitchListTile(
            title: const Text('Start breaks automatically'),
            subtitle: const Text('Otherwise you tap Start for each break'),
            value: s.autoStartBreaks,
            onChanged: (v) => update((s) => s.copyWith(autoStartBreaks: v)),
          ),
          SwitchListTile(
            title: const Text('Start focus automatically'),
            subtitle: const Text('Never after a long break'),
            value: s.autoStartFocus,
            onChanged: (v) => update((s) => s.copyWith(autoStartFocus: v)),
          ),
          const SectionHeader('Daily goal'),
          StepperTile(
            title: 'Pomodoros per day',
            value: s.dailyGoal,
            min: TimerSettings.dailyGoalRange.min,
            max: TimerSettings.dailyGoalRange.max,
            onChanged: (v) => update((s) => s.copyWith(dailyGoal: v)),
          ),
          const SectionHeader('Alarm sound'),
          for (final sound in AlarmSound.values)
            ListTile(
              leading: Icon(
                sound == s.alarmSound
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: sound == s.alarmSound
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
              title: Text(sound.label),
              selected: sound == s.alarmSound,
              trailing: IconButton(
                tooltip: 'Play',
                icon: const Icon(Icons.play_circle_outline),
                onPressed: () => context.read<TimerAlerts>().preview(sound),
              ),
              onTap: () => update((s) => s.copyWith(alarmSound: sound)),
            ),
          const _Note(
              'The alarm uses your phone\'s alarm volume, so it rings even on silent.'),
          const SectionHeader('Focus aids'),
          ListTile(
            title: const Text('Background noise'),
            subtitle: const Text('Plays while focus runs'),
            trailing: DropdownButton<NoiseType>(
              value: s.noise,
              underline: const SizedBox.shrink(),
              items: [
                for (final n in NoiseType.values)
                  DropdownMenuItem(value: n, child: Text(n.label)),
              ],
              onChanged: (n) {
                if (n != null) update((s) => s.copyWith(noise: n));
              },
            ),
          ),
          ListTile(
            title: const Text('Noise volume'),
            subtitle: Slider(
              value: s.noiseVolume,
              divisions: 10,
              label: '${(s.noiseVolume * 100).round()}%',
              onChanged: s.noise == NoiseType.off
                  ? null
                  : (v) => update((s) => s.copyWith(noiseVolume: v)),
            ),
          ),
          SwitchListTile(
            title: const Text('Keep screen on during focus'),
            subtitle: const Text('Also keeps the noise playing reliably'),
            value: s.keepScreenOn,
            onChanged: (v) => update((s) => s.copyWith(keepScreenOn: v)),
          ),
          const SectionHeader('Notification blocking'),
          SwitchListTile(
            title: const Text('Block automatically during focus'),
            subtitle: const Text(
                'Turn off to block only when you switch Study mode on'),
            value: s.blockDuringFocus,
            onChanged: (v) => update((s) => s.copyWith(blockDuringFocus: v)),
          ),
          ListTile(
            title: const Text('Blocked apps'),
            subtitle: Text(plural(inbox.status.blocked.length, 'app')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(BlockedAppsScreen.route()),
          ),
          const SectionHeader('Permissions'),
          _PermissionTile(
            title: 'Notifications',
            granted: _notificationsOn,
            grantedText: 'Allowed',
            deniedText: 'Off: you won\'t hear when a session ends',
            onFix: () async {
              await context.read<TimerAlerts>().requestPermission();
              await _checkPermissions();
            },
          ),
          _PermissionTile(
            title: 'Exact alarms',
            granted: _exactAlarms,
            grantedText: 'Allowed: alarms ring on time',
            deniedText: 'Off: alarms may ring a few minutes late',
            onFix: () => context.read<TimerAlerts>().openExactAlarmSettings(),
          ),
          _PermissionTile(
            title: 'Notification access',
            granted: inbox.status.accessGranted,
            grantedText: 'Allowed: blocking and the inbox work',
            deniedText: 'Needed for blocking and the inbox',
            onFix: inbox.openAccessSettings,
          ),
          ListTile(
            title: const Text('Alarms late or blocking stops?'),
            subtitle: const Text(
                'Some phones stop apps in the background. In App info, set '
                'battery use to "Unrestricted". Don\'t use Force stop: it '
                'cancels scheduled alarms.'),
            trailing: TextButton(
              onPressed: inbox.openAppInfo,
              child: const Text('App info'),
            ),
          ),
          const SectionHeader('Your data'),
          ListTile(
            leading: const Icon(Icons.ios_share),
            title: const Text('Export history (CSV)'),
            onTap: () => exportHistoryCsv(context),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline,
                color: Theme.of(context).colorScheme.error),
            title: const Text('Delete all history'),
            onTap: () async {
              final history = context.read<HistoryController>();
              final ok = await confirm(
                context,
                title: 'Delete all history?',
                message: 'All focus sessions and stats are removed. '
                    'Tasks and subjects stay.',
                action: 'Delete',
                destructive: true,
              );
              if (ok) await history.clear();
            },
          ),
          const _Note('Everything stays on this phone. The app has no '
              'internet access.'),
          if (kDebugMode) ...[
            const SectionHeader('Developer'),
            SwitchListTile(
              title: const Text('Test mode'),
              subtitle: const Text('Every minute lasts one second'),
              value: s.testMode,
              onChanged: (v) => update((s) => s.copyWith(testMode: v)),
            ),
          ],
        ],
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.title,
    required this.granted,
    required this.grantedText,
    required this.deniedText,
    required this.onFix,
  });

  final String title;
  final bool? granted;
  final String grantedText;
  final String deniedText;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ok = granted ?? false;
    return ListTile(
      leading: Icon(
        ok ? Icons.check_circle : Icons.error_outline,
        color: ok ? scheme.primary : scheme.error,
      ),
      title: Text(title),
      subtitle: Text(granted == null ? 'Checking…' : (ok ? grantedText : deniedText)),
      trailing: ok || granted == null
          ? null
          : TextButton(onPressed: onFix, child: const Text('Allow')),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Text(
        text,
        style: theme.textTheme.bodySmall
            ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}
