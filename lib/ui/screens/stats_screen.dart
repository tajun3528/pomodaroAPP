import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/formatting.dart';
import '../../core/stats_calculator.dart';
import '../../models/study.dart';
import '../../state/history_controller.dart';
import '../../state/inbox_controller.dart';
import '../../state/settings_controller.dart';
import '../../state/study_controller.dart';
import '../export.dart';
import '../theme.dart';
import '../widgets/common.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final history = context.watch<HistoryController>();
    final study = context.watch<StudyController>();
    final inbox = context.watch<InboxController>();
    final goal =
        context.select<SettingsController, int>((s) => s.value.dailyGoal);
    final now = DateTime.now();
    final stats = history.stats;
    final today = stats.dayTotal(now);
    final week = stats.lastDays(now, 7);
    final streak = stats.streak(now, goal);
    final weekStart = week.first.day;
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final bySubject = stats.focusBySubject(weekStart, tomorrow);
    final weekFocus = week.fold(Duration.zero, (sum, d) => sum + d.focus);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stats'),
        actions: [
          IconButton(
            tooltip: 'Export history (CSV)',
            icon: const Icon(Icons.ios_share),
            onPressed: () => exportHistoryCsv(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          _TileRow(
            children: [
              Expanded(
                child: _StatTile(
                  label: 'Pomodoros today',
                  value: '${today.pomodoros}',
                  note: 'Goal $goal',
                  meter: (today.pomodoros / goal).clamp(0.0, 1.0),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  label: 'Focus today',
                  value: formatMinutes(today.focus),
                  note: '${formatMinutes(weekFocus)} in 7 days',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _TileRow(
            children: [
              Expanded(
                child: _StatTile(
                  label: 'Streak',
                  value: plural(streak.current, 'day'),
                  note: 'Best ${plural(streak.best, 'day')}',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  label: 'Notifications blocked',
                  value: '${inbox.blockedOn(now)}',
                  note: '${inbox.blockedInLastDays(now, 7)} in 7 days',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _WeekCard(days: week, goal: goal),
          const SizedBox(height: 12),
          _SubjectCard(bySubject: bySubject, study: study),
          const SizedBox(height: 12),
          _HistoryCard(sessions: history.sessions, study: study),
        ],
      ),
    );
  }
}

/// Two stat tiles side by side, stretched to the same height.
class _TileRow extends StatelessWidget {
  const _TileRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
}

/// label · value · note, with an optional goal meter.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.note,
    this.meter,
  });

  final String label;
  final String value;
  final String note;
  final double? meter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ChartColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: colors.inkSecondary)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600, color: colors.inkPrimary),
              ),
            ),
            if (meter != null) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: meter,
                  minHeight: 6,
                  color: colors.bar,
                  backgroundColor: colors.track,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(note,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.inkSecondary)),
          ],
        ),
      ),
    );
  }
}

/// Completed pomodoros for the last 7 days: one series, one color, a goal
/// reference line, a tap-to-inspect label and a table view.
class _WeekCard extends StatefulWidget {
  const _WeekCard({required this.days, required this.goal});

  final List<DayTotal> days;
  final int goal;

  @override
  State<_WeekCard> createState() => _WeekCardState();
}

class _WeekCardState extends State<_WeekCard> {
  int? _selected;
  bool _table = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ChartColors.of(context);
    final days = widget.days;
    final selected = _selected ?? days.length - 1;
    final peak = days.fold<int>(
        widget.goal, (top, d) => math.max(top, d.pomodoros));
    final interval = peak <= 5 ? 1.0 : peak <= 10 ? 2.0 : peak <= 20 ? 4.0 : 5.0;
    final maxY = (peak / interval).ceil() * interval + interval;
    final axisStyle = theme.textTheme.bodySmall?.copyWith(
        color: colors.inkSecondary, fontFeatures: tabularFigures);
    String dayName(int i) =>
        i == days.length - 1 ? 'Today' : DateFormat.E().format(days[i].day);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pomodoros, last 7 days', style: theme.textTheme.titleMedium),
            Text('Tap a day for details.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.inkSecondary)),
            const SizedBox(height: 16),
            if (_table)
              _WeekTable(days: days, dayName: dayName)
            else
              SizedBox(
                height: 220,
                child: BarChart(
                  BarChartData(
                    minY: 0,
                    maxY: maxY,
                    alignment: BarChartAlignment.spaceAround,
                    barGroups: [
                      for (final (i, d) in days.indexed)
                        BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: d.pomodoros.toDouble(),
                              color: colors.bar,
                              width: 20,
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4)),
                            ),
                          ],
                          showingTooltipIndicators: i == selected ? [0] : [],
                        ),
                    ],
                    barTouchData: BarTouchData(
                      handleBuiltInTouches: false,
                      touchCallback: (event, response) {
                        final index = response?.spot?.touchedBarGroupIndex;
                        if (event.isInterestedForInteractions &&
                            index != null &&
                            index != _selected) {
                          setState(() => _selected = index);
                        }
                      },
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => colors.tooltip,
                        tooltipBorderRadius: BorderRadius.circular(8),
                        tooltipPadding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          final d = days[group.x];
                          return BarTooltipItem(
                            '${dayName(group.x)}\n',
                            TextStyle(
                                color: colors.onTooltip,
                                fontWeight: FontWeight.w600),
                            children: [
                              TextSpan(
                                text:
                                    '${plural(d.pomodoros, 'pomodoro')} · ${formatMinutes(d.focus)}',
                                style: TextStyle(
                                    color: colors.onTooltip,
                                    fontWeight: FontWeight.normal),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    gridData: FlGridData(
                      drawVerticalLine: false,
                      horizontalInterval: interval,
                      getDrawingHorizontalLine: (_) =>
                          FlLine(color: colors.grid, strokeWidth: 1),
                    ),
                    borderData: FlBorderData(
                      show: true,
                      border: Border(
                          bottom: BorderSide(color: colors.axis, width: 1)),
                    ),
                    extraLinesData: ExtraLinesData(
                      extraLinesOnTop: false,
                      horizontalLines: [
                        HorizontalLine(
                          y: widget.goal.toDouble(),
                          color: colors.goal,
                          strokeWidth: 1,
                          label: HorizontalLineLabel(
                            show: true,
                            alignment: Alignment.topRight,
                            padding: const EdgeInsets.only(right: 2, bottom: 2),
                            style: axisStyle,
                            labelResolver: (_) => 'Goal ${widget.goal}',
                          ),
                        ),
                      ],
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          interval: interval,
                          getTitlesWidget: (value, meta) => SideTitleWidget(
                            meta: meta,
                            child: Text(value.toInt().toString(), style: axisStyle),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          getTitlesWidget: (value, meta) {
                            final i = value.toInt();
                            final isToday = i == days.length - 1;
                            return SideTitleWidget(
                              meta: meta,
                              child: Text(
                                dayName(i),
                                style: isToday
                                    ? axisStyle?.copyWith(
                                        color: colors.inkPrimary,
                                        fontWeight: FontWeight.w700)
                                    : axisStyle,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: Icon(_table ? Icons.bar_chart : Icons.table_rows_outlined,
                    size: 18),
                label: Text(_table ? 'Show chart' : 'Show as table'),
                onPressed: () => setState(() => _table = !_table),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekTable extends StatelessWidget {
  const _WeekTable({required this.days, required this.dayName});

  final List<DayTotal> days;
  final String Function(int) dayName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(fontFeatures: tabularFigures);
    final head = theme.textTheme.labelMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Table(
      columnWidths: const {
        0: FlexColumnWidth(),
        1: IntrinsicColumnWidth(),
        2: IntrinsicColumnWidth(),
      },
      children: [
        TableRow(children: [
          Text('Day', style: head),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text('Pomodoros', style: head, textAlign: TextAlign.right),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text('Focus', style: head, textAlign: TextAlign.right),
          ),
        ]),
        for (final (i, d) in days.indexed)
          TableRow(children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                  '${dayName(i)}${i == days.length - 1 ? '' : ' ${d.day.day}'}',
                  style: style),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 0, 6),
              child: Text('${d.pomodoros}', style: style, textAlign: TextAlign.right),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 0, 6),
              child: Text(formatMinutes(d.focus),
                  style: style, textAlign: TextAlign.right),
            ),
          ]),
      ],
    );
  }
}

/// Ranked bars in one color, largest first; the subject's own color is a
/// swatch beside its name, and the value sits in text ink at the bar's end.
class _SubjectCard extends StatelessWidget {
  const _SubjectCard({required this.bySubject, required this.study});

  final Map<String?, Duration> bySubject;
  final StudyController study;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ChartColors.of(context);
    final entries = bySubject.entries
        .where((e) => e.value > Duration.zero)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final max = entries.isEmpty ? Duration.zero : entries.first.value;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Focus time by subject, last 7 days',
                style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            if (entries.isEmpty)
              Text(
                'Pick a subject on the Timer to see where your time goes.',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: colors.inkSecondary),
              ),
            for (final e in entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 112,
                      child: Row(
                        children: [
                          SubjectDot(color: study.subjectById(e.key)?.color, size: 10),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              study.subjectById(e.key)?.name ?? 'No subject',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, c) => Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            height: 12,
                            width: math.max(
                                4, c.maxWidth * e.value.inSeconds / max.inSeconds),
                            decoration: BoxDecoration(
                              color: colors.bar,
                              borderRadius: const BorderRadius.horizontal(
                                  right: Radius.circular(4)),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 76,
                      child: Text(
                        formatMinutes(e.value),
                        textAlign: TextAlign.right,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontFeatures: tabularFigures),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HistoryCard extends StatefulWidget {
  const _HistoryCard({required this.sessions, required this.study});

  final List<FocusSession> sessions;
  final StudyController study;

  @override
  State<_HistoryCard> createState() => _HistoryCardState();
}

class _HistoryCardState extends State<_HistoryCard> {
  static const _pageSize = 15;
  int _shown = _pageSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recent = widget.sessions.reversed.toList();
    final visible = recent.take(_shown).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('History', style: theme.textTheme.titleMedium),
            ),
            if (recent.isEmpty)
              const EmptyState(
                icon: Icons.history,
                title: 'No sessions yet',
                message: 'Finished focus sessions show up here.',
              ),
            for (final s in visible) _SessionTile(session: s, study: widget.study),
            if (recent.length > _shown)
              Center(
                child: TextButton(
                  onPressed: () => setState(() => _shown += _pageSize),
                  child: Text('Show more (${recent.length - _shown})'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session, required this.study});

  final FocusSession session;
  final StudyController study;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final theme = Theme.of(context);
    final subject = study.subjectById(s.subjectId);
    final task = study.taskById(s.taskId);
    final when = '${DateFormat.MMMEd().format(s.startedAt)} · '
        '${formatClock(s.startedAt)}–${formatClock(s.endedAt)}';
    return ListTile(
      dense: true,
      leading: Icon(
        s.completed ? Icons.check_circle : Icons.timelapse,
        color: s.completed ? theme.colorScheme.primary : theme.colorScheme.outline,
        semanticLabel: s.completed ? 'Completed' : 'Stopped early',
      ),
      title: Text(
        [subject?.name ?? 'No subject', ?task?.title].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(s.completed ? when : '$when · stopped early'),
      trailing: Text(formatMinutes(s.focused),
          style: theme.textTheme.bodyMedium?.copyWith(fontFeatures: tabularFigures)),
      onLongPress: () async {
        final history = context.read<HistoryController>();
        final ok = await confirm(
          context,
          title: 'Delete this session?',
          message: 'It is removed from your history and stats.',
          action: 'Delete',
          destructive: true,
        );
        if (ok) await history.delete(s.id);
      },
    );
  }
}
