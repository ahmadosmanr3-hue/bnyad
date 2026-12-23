import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:nutrify/l10n/localized_numbers.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import 'step_models.dart';
import 'step_strings.dart';
import 'step_tracker.dart';

class DailyActivityWidget extends StatelessWidget {
  final StepTracker tracker;
  final String locale;
  final bool isDark;
  final VoidCallback? onTap;
  const DailyActivityWidget({
    super.key,
    required this.tracker,
    required this.locale,
    required this.isDark,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: tracker,
    builder: (context, _) {
      final s = StepStrings(locale), count = tracker.todaySteps;
      final ink = isDark ? AppTheme.slate100 : AppTheme.slate800;
      final muted = isDark ? AppTheme.slate400 : AppTheme.slate600;
      return Semantics(
        button: onTap != null,
        child: Material(
          color: isDark
              ? AppTheme.brandTeal.withValues(alpha: .10)
              : AppTheme.brandTeal.withValues(alpha: .06),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            key: const ValueKey('daily-activity'),
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.directions_walk_rounded,
                        size: 20,
                        color: AppTheme.brandTeal,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.text('activity'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: ink,
                          ),
                        ),
                      ),
                      if (onTap != null)
                        const Icon(
                          // This IconData mirrors itself in RTL.
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: AppTheme.brandTeal,
                        ),
                    ],
                  ),
                  if (tracker.simulated)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        s.text('demo'),
                        key: const ValueKey('simulated-steps'),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: muted,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  if (count != null) ...[
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          '${s.rtl ? ltrFragment('$count / ${tracker.goal}') : '$count / ${tracker.goal}'} ${s.text('steps')}',
                          key: const ValueKey('step-count'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: ink,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          '${(tracker.progress * 100).round()}%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: tracker.progress,
                          minHeight: 5,
                          color: AppTheme.brandTeal,
                          backgroundColor: AppTheme.brandTeal.withValues(
                            alpha: .12,
                          ),
                          semanticsLabel: s.text('activity'),
                          semanticsValue:
                              '${(tracker.progress * 100).round()}%',
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const ExcludeSemantics(
                          child: Icon(
                            Icons.local_fire_department_rounded,
                            size: 18,
                            color: AppTheme.brandOrange,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '≈${tracker.walking?.calories ?? '—'} ${s.text('burned')}',
                            key: const ValueKey('walking-calories'),
                            style: TextStyle(
                              fontSize: 12,
                              color: muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('walking-calories-info'),
                          tooltip: s.text('calorieInfoTitle'),
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: muted,
                          ),
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (context) => Directionality(
                              textDirection: s.rtl
                                  ? TextDirection.rtl
                                  : TextDirection.ltr,
                              child: AlertDialog(
                                title: Text(s.text('calorieInfoTitle')),
                                scrollable: true,
                                content: Text(s.text('calorieInfo')),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: Text(s.text('close')),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else
                    Text(
                      s.status(
                        kIsWeb && !tracker.simulated
                            ? StepStatus.unavailable
                            : tracker.status,
                      ),
                      style: TextStyle(fontSize: 12, color: muted, height: 1.4),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

void openStepDetails(
  BuildContext context,
  StepTracker tracker,
  String locale,
  bool isDark,
) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          StepDetailsScreen(tracker: tracker, locale: locale, isDark: isDark),
    ),
  );
}

class StepDetailsScreen extends StatelessWidget {
  final StepTracker tracker;
  final String locale;
  final bool isDark;
  const StepDetailsScreen({
    super.key,
    required this.tracker,
    required this.locale,
    required this.isDark,
  });
  StepStrings get s => StepStrings(locale);

  Future<void> _connect(BuildContext context) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.text('privacyTitle')),
        scrollable: true,
        content: Text(
          tracker.simulated ? s.text('demoNote') : s.text('privacy'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.text('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.text('allow')),
          ),
        ],
      ),
    );
    if (accepted == true && context.mounted) await tracker.connect();
  }

  Future<void> _manual(BuildContext context) async {
    final value = await showDialog<int>(
      context: context,
      builder: (_) => _StepGoalDialog(goal: tracker.goal, strings: s),
    );
    if (value != null) await tracker.setManualGoal(value);
  }

  Future<void> _history(BuildContext context) async {
    final selected = {...tracker.confirmedDays};
    final days = tracker.pastDays;
    final value = await showDialog<Set<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(s.text('review')),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.text('reviewHint')),
              if (days.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(s.text('noHistory')),
                ),
              for (final day in days)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(day.date),
                  subtitle: Text('${day.steps} ${s.text('steps')}'),
                  value: selected.contains(day.date),
                  onChanged: (value) => setState(() {
                    if (value == true) {
                      selected.add(day.date);
                    } else {
                      selected.remove(day.date);
                    }
                  }),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.text('cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, selected),
              child: Text(s.text('confirmDays')),
            ),
          ],
        ),
      ),
    );
    if (value != null) await tracker.confirmHistory(value);
  }

  Widget _button(String label, VoidCallback? onPressed, {Key? key}) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: OutlinedButton(
      key: key,
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: isDark ? AppTheme.slate100 : AppTheme.slate800,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(label, textAlign: TextAlign.center),
      ),
    ),
  );

  Widget _section(Widget child) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Material(
      color: isDark ? AppTheme.slate800 : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: isDark ? AppTheme.slate700 : AppTheme.slate200),
      ),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  );

  Widget _disclosure(
    String title,
    IconData icon,
    List<Widget> children, {
    Key? key,
  }) => _section(
    ExpansionTile(
      key: key,
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(top: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      shape: const Border(),
      collapsedShape: const Border(),
      leading: Icon(icon, color: AppTheme.brandTeal),
      title: Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      children: children,
    ),
  );
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: s.rtl ? TextDirection.rtl : TextDirection.ltr,
    child: Scaffold(
      appBar: AppBar(title: Text(s.text('activity'))),
      body: AnimatedBuilder(
        animation: tracker,
        builder: (context, _) {
          final webUnavailable = kIsWeb && !tracker.simulated;
          final suggestion = tracker.recommendation;
          final last = tracker.lastUpdated;
          return RefreshIndicator(
            onRefresh: () => tracker.refresh(force: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DailyActivityWidget(
                          tracker: tracker,
                          locale: locale,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Text(
                              '${s.text('today')}: ${ltrFragment(stepDateKey(tracker.clock()))}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (tracker.connected)
                              Text(
                                s.text('connected'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? AppTheme.slate100
                                      : AppTheme.slate800,
                                ),
                              ),
                          ],
                        ),
                        if (last != null)
                          Text(
                            '${s.text('updated')}: ${ltrFragment(stepDateKey(last))} '
                            '${last.hour.toString().padLeft(2, '0')}:${last.minute.toString().padLeft(2, '0')}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        if (!tracker.connected ||
                            tracker.status == StepStatus.denied)
                          _button(
                            s.text('connect'),
                            webUnavailable || tracker.busy
                                ? null
                                : () => _connect(context),
                            key: const ValueKey('connect-steps'),
                          ),
                        if (tracker.connected)
                          _button(
                            s.text('refresh'),
                            tracker.busy
                                ? null
                                : () => tracker.refresh(force: true),
                          ),
                        _section(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${s.text('goal')}: ${tracker.goal}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              _button(
                                s.text('manual'),
                                () => _manual(context),
                                key: const ValueKey('manual-step-goal'),
                              ),
                              const SizedBox(height: 8),
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                title: Text(s.text('automatic')),
                                subtitle: Text(s.text('automaticHint')),
                                value: tracker.automatic,
                                onChanged: (value) =>
                                    tracker.setAutomatic(value),
                              ),
                              if (needsGentleStepGoals(tracker.profile()))
                                Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Text(s.text('gentle')),
                                ),
                              _button(
                                s.text('review'),
                                tracker.connected
                                    ? () => _history(context)
                                    : null,
                              ),
                              Text(
                                '${s.text('historyCount')}: ${ltrFragment('${tracker.pastDays.where((d) => tracker.confirmedDays.contains(d.date)).length} / 14')}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              if (suggestion != null) ...[
                                const SizedBox(height: 12),
                                Text(
                                  '${s.text('suggested')}: $suggestion ${s.text('steps')}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                _button(s.text('accept'), () async {
                                  final accepted = await showDialog<bool>(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      title: Text(s.text('suggested')),
                                      content: Text(
                                        '${tracker.goal} → $suggestion ${s.text('steps')}',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context, false),
                                          child: Text(s.text('cancel')),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context, true),
                                          child: Text(s.text('accept')),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (accepted == true) {
                                    await tracker.acceptRecommendation(
                                      expected: suggestion,
                                    );
                                  }
                                }),
                              ],
                            ],
                          ),
                        ),
                        _disclosure(
                          s.text('howItWorks'),
                          Icons.info_outline_rounded,
                          [
                            Text(
                              '${s.text('initial')}: ${initialStepGoal(tracker.profile())} ${s.text('steps')}',
                            ),
                            const SizedBox(height: 12),
                            Text(s.text('algorithm')),
                            const SizedBox(height: 16),
                            Text(
                              s.text('calorieInfoTitle'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(s.text('calorieNote')),
                            if (tracker.simulated) ...[
                              const SizedBox(height: 12),
                              Text(s.text('demoNote')),
                            ],
                          ],
                        ),
                        _disclosure(
                          s.text('healthConnection'),
                          Icons.health_and_safety_outlined,
                          [
                            if (tracker.connected) ...[
                              Text(s.text('connectionSaved')),
                              const SizedBox(height: 12),
                            ],
                            Text(s.text('privacy')),
                            _button(
                              s.text('manage'),
                              webUnavailable || tracker.simulated
                                  ? null
                                  : () async {
                                      try {
                                        await tracker.provider.openSettings();
                                      } catch (_) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(s.text('error')),
                                            ),
                                          );
                                        }
                                      }
                                    },
                            ),
                            if (tracker.connected)
                              _button(
                                s.text('disconnect'),
                                () => tracker.disconnect(),
                                key: const ValueKey('disconnect-steps'),
                              ),
                            const SizedBox(height: 12),
                            Text(
                              s.text('revoke'),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                          key: const ValueKey('health-connection-details'),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

int? parseStepGoal(String value) {
  const arabic = '٠١٢٣٤٥٦٧٨٩', persian = '۰۱۲۳۴۵۶۷۸۹';
  final normalized = value.trim().split('').map((c) {
    final a = arabic.indexOf(c), p = persian.indexOf(c);
    return a >= 0
        ? '$a'
        : p >= 0
        ? '$p'
        : c;
  }).join();
  if (!RegExp(r'^\d{1,5}$').hasMatch(normalized)) return null;
  final result = int.tryParse(normalized);
  return result != null && result >= 1 && result <= 20000 ? result : null;
}

class _StepGoalDialog extends StatefulWidget {
  final int goal;
  final StepStrings strings;
  const _StepGoalDialog({required this.goal, required this.strings});
  @override
  State<_StepGoalDialog> createState() => _StepGoalDialogState();
}

class _StepGoalDialogState extends State<_StepGoalDialog> {
  late final controller = TextEditingController(text: '${widget.goal}');
  bool invalid = false;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void saveGoal() {
    if (ModalRoute.of(context)?.isCurrent != true) return;

    final value = parseStepGoal(controller.text);
    if (value == null) {
      setState(() => invalid = true);
    } else {
      Navigator.pop(context, value);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.strings.text('manual')),
    scrollable: true,
    content: TextField(
      key: const ValueKey('step-goal-input'),
      textDirection: TextDirection.ltr,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => saveGoal(),
      onChanged: (_) {
        if (invalid) setState(() => invalid = false);
      },
      controller: controller,
      keyboardType: TextInputType.number,
      maxLength: 5,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩۰-۹]')),
      ],
      decoration: InputDecoration(
        labelText: widget.strings.text('goal'),
        helperText: widget.strings.text('range'),
        helperMaxLines: 3,
        errorText: invalid ? widget.strings.text('range') : null,
        errorMaxLines: 3,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(widget.strings.text('cancel')),
      ),
      TextButton(onPressed: saveGoal, child: Text(widget.strings.text('save'))),
    ],
  );
}
