import 'package:bubbles_sheet_example/src/theme.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Disposes [notifiers] when the sheet body it wraps leaves the tree.
///
/// State that the pinned button and the body share has to be created before
/// the sheet opens. The sheet's future is no place to dispose it: it completes
/// on pop, while the sheet is still on screen animating out.
class DisposeWithSheet extends StatefulWidget {
  const DisposeWithSheet({required this.notifiers, required this.child, super.key});

  final List<ChangeNotifier> notifiers;
  final Widget child;

  @override
  State<DisposeWithSheet> createState() => _DisposeWithSheetState();
}

class _DisposeWithSheetState extends State<DisposeWithSheet> {
  @override
  void dispose() {
    for (final notifier in widget.notifiers) {
      notifier.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// An inset group of rows or fields with hairlines between them.
class Group extends StatelessWidget {
  const Group({required this.children, this.color, this.dividerIndent = 16, super.key});

  final List<Widget> children;
  final Color? color;
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color ?? Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 1, indent: dividerIndent),
            child,
          ],
        ],
      ),
    );
  }
}

/// A rounded square holding an icon in the accent colour.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {this.size = 36, super.key});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: coral.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(size / 3.6),
      ),
      child: Icon(icon, size: size * 0.55, color: accentInk(context)),
    );
  }
}
