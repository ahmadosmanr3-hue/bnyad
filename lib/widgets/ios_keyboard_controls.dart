import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The iOS number and phone pads do not have a Return/Done key. Reserve room
/// for a Flutter action in the same inset that the system keyboard uses.
class IosKeyboardControls extends StatefulWidget {
  const IosKeyboardControls({super.key, required this.child});
  final Widget child;

  @override
  State<IosKeyboardControls> createState() => _IosKeyboardControlsState();
}

class _IosKeyboardControlsState extends State<IosKeyboardControls> {
  static const _toolbarHeight = 48.0;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusChanged);
  }

  void _focusChanged() => setState(() {});

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return widget.child;
    }
    final media = MediaQuery.of(context);
    final focused = FocusManager.instance.primaryFocus;
    final editable = focused?.context
        ?.findAncestorWidgetOfExactType<EditableText>();
    final type = editable?.keyboardType;
    final show =
        media.viewInsets.bottom > 0 &&
        (type?.index == TextInputType.number.index ||
            type == TextInputType.phone);
    return Actions(
      actions: {
        EditableTextTapUpOutsideIntent:
            CallbackAction<EditableTextTapUpOutsideIntent>(
              onInvoke: (intent) {
                intent.focusNode.unfocus();
                return null;
              },
            ),
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          MediaQuery(
            data: show
                ? media.copyWith(
                    viewInsets: media.viewInsets.copyWith(
                      bottom: media.viewInsets.bottom + _toolbarHeight,
                    ),
                  )
                : media,
            child: widget.child,
          ),
          if (show)
            Positioned(
              bottom: media.viewInsets.bottom,
              left: 0,
              right: 0,
              height: _toolbarHeight,
              child: TextFieldTapRegion(
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  elevation: 2,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      key: const ValueKey('ios-keyboard-done'),
                      onPressed: () =>
                          FocusManager.instance.primaryFocus?.unfocus(),
                      child: Text(switch (Localizations.localeOf(
                        context,
                      ).languageCode) {
                        'ar' => 'تم',
                        'ckb' || 'ku' => 'تەواو',
                        _ => 'Done',
                      }),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
