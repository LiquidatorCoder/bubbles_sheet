import 'package:bubbles_sheet/src/sheet_accessibility.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// The one tappable behind the chrome's buttons: tap, keyboard focus and
/// activation, pointer cursor and press feedback.
///
/// Internal: not exported from the package barrel.
@internal
class BubblesPressable extends StatefulWidget {
  const BubblesPressable({
    required this.onTap,
    required this.focusColor,
    required this.builder,
    this.shape = const CircleBorder(),
    this.pressedScale = 1,
    this.pressedOpacity = 1,
    this.layout,
    super.key,
  });

  /// Null disables: no tap, no focus, no feedback.
  final VoidCallback? onTap;

  /// The keyboard focus ring.
  final Color focusColor;

  /// The outline the focus ring follows.
  final OutlinedBorder shape;

  final double pressedScale;
  final double pressedOpacity;

  /// Places the visual inside the tappable area, which may be larger than it.
  final Widget Function(Widget visual)? layout;

  /// The visual; `down` is true while a finger holds it.
  final Widget Function(BuildContext context, bool down) builder;

  @override
  State<BubblesPressable> createState() => _BubblesPressableState();
}

class _BubblesPressableState extends State<BubblesPressable> {
  bool _down = false;
  bool _focused = false;

  void _setDown(bool down) => setState(() => _down = down);

  @override
  void didUpdateWidget(BubblesPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A finger still holding must not leave it pressed once enabled again.
    if (widget.onTap == null) _down = false;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final down = _down;
    final reduced = bubblesReduceMotion(disableAnimations: MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final duration = Duration(milliseconds: down ? 100 : 180);

    Widget visual = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
        shape: widget.shape.copyWith(
          side: _focused
              ? BorderSide(color: widget.focusColor, width: 2, strokeAlign: BorderSide.strokeAlignOutside)
              : BorderSide.none,
        ),
      ),
      child: widget.builder(context, down),
    );
    if (widget.pressedOpacity != 1) {
      visual = AnimatedOpacity(
        opacity: down ? widget.pressedOpacity : 1,
        duration: duration,
        curve: Curves.easeOut,
        child: visual,
      );
    }
    if (widget.pressedScale != 1) {
      visual = AnimatedScale(
        scale: down && !reduced ? widget.pressedScale : 1,
        duration: duration,
        // In quickly, out with a little give.
        curve: down ? Curves.easeOut : Curves.easeOutBack,
        child: visual,
      );
    }

    return FocusableActionDetector(
      enabled: enabled,
      // The callers' Semantics already describes the button; a focus node of
      // its own would take the label's place as the thing a finder or screen
      // reader lands on.
      includeFocusSemantics: false,
      mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call()),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: (_) => widget.onTap?.call()),
      },
      // GestureDetector's own semantics offer a tap whenever it has a
      // recognizer, disabled or not.
      child: Semantics(
        onTap: widget.onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          // Attached even when disabled: dropping them mid-press disposes the
          // recognizer during build, and its onTapCancel calls setState there.
          onTapDown: (_) {
            if (widget.onTap != null) _setDown(true);
          },
          onTapUp: (_) => _setDown(false),
          onTapCancel: () => _setDown(false),
          onTap: widget.onTap,
          child: widget.layout?.call(visual) ?? visual,
        ),
      ),
    );
  }
}
