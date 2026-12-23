import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:nutrify/l10n/app_localizations.dart';
import 'package:nutrify/navigation/main_shell_tabs.dart';
import 'package:nutrify/providers/app_state.dart';
import 'package:nutrify/theme/app_theme.dart';

/// Preserve shell indices, including when the reading direction changes.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.t,
    required this.isDark,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final AppLocalizations t;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final premium = context.select<AppState, bool>((s) => s.hasPremiumFeatures);
    final c = Theme.of(context).colorScheme;
    final labels = switch (t.locale) {
      'ar' => ['الإعدادات', 'السجل', 'الرئيسية', 'الخطة', 'المسح'],
      'ku' || 'ckb' => ['ڕێکخستن', 'تۆمار', 'سەرەکی', 'پلان', 'سکان'],
      _ => ['Settings', 'Food log', 'Home', 'Plan', 'Scan'],
    };
    final descriptions = [
      t.settings,
      t.foodLog,
      t.dashboard,
      t.mealPlan,
      t.foodScanner,
    ];
    const icons = [
      (Icons.settings_outlined, Icons.settings_rounded),
      (Icons.restaurant_outlined, Icons.restaurant_rounded),
      (Icons.home_outlined, Icons.home_rounded),
      (Icons.event_note_outlined, Icons.event_note_rounded),
      (Icons.center_focus_strong_outlined, Icons.center_focus_strong),
    ];
    return Material(
      color: c.surface,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: Theme.of(context).dividerTheme.color ?? c.outlineVariant,
              ),
            ),
          ),
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 64),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: Row(
                children: List.generate(icons.length, (i) {
                  final active = selectedIndex == i;
                  final locked = !premium && i >= MainShellTab.mealPlan;
                  final color = active
                      ? c.primary
                      : (isDark ? AppTheme.slate300 : AppTheme.slate600);
                  return Expanded(
                    child: Semantics(
                      button: true,
                      selected: active,
                      label: locked
                          ? '${descriptions[i]} · ${t.premiumLocked}'
                          : descriptions[i],
                      child: Tooltip(
                        message: descriptions[i],
                        excludeFromSemantics: true,
                        child: InkWell(
                          onTap: () {
                            if (!active) {
                              HapticFeedback.selectionClick();
                              onDestinationSelected(i);
                            }
                          },
                          child: ExcludeSemantics(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 7,
                                horizontal: 2,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: active
                                          ? color.withValues(alpha: .12)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: SizedBox(
                                      width: 50,
                                      height: 30,
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          Icon(
                                            active ? icons[i].$2 : icons[i].$1,
                                            color: color,
                                            size: 23,
                                          ),
                                          if (locked)
                                            PositionedDirectional(
                                              end: 1,
                                              top: 0,
                                              child: Icon(
                                                Icons.lock_rounded,
                                                color: color,
                                                size: 11,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      labels[i],
                                      style: TextStyle(
                                        color: color,
                                        fontWeight: active
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        fontSize: 12,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
