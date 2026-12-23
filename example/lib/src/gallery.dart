import 'package:bubbles_sheet_example/src/demos/basics.dart';
import 'package:bubbles_sheet_example/src/demos/branded.dart';
import 'package:bubbles_sheet_example/src/demos/content.dart';
import 'package:bubbles_sheet_example/src/demos/flows.dart';
import 'package:bubbles_sheet_example/src/demos/forms.dart';
import 'package:bubbles_sheet_example/src/widgets.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Opens a sheet and completes with what it popped.
typedef OpenSheet = Future<Object?> Function(BuildContext context);

typedef _Demo = ({String slug, IconData icon, String title, String about, OpenSheet open});

/// The home screen: every demo, grouped by what it shows.
class Gallery extends StatefulWidget {
  const Gallery({required this.onSort, required this.onToggleTheme, super.key});

  final OpenSheet onSort;
  final ValueChanged<Brightness> onToggleTheme;

  @override
  State<Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<Gallery> {
  final _result = ValueNotifier<String?>(null);

  @override
  void dispose() {
    _result.dispose();
    super.dispose();
  }

  Future<void> _open(BuildContext context, OpenSheet open) async {
    final value = await open(context);
    if (mounted) _result.value = 'result: $value';
  }

  List<(String, List<_Demo>)> get _sections => [
    (
      'Basics',
      [
        (
          slug: 'fit-large',
          icon: Icons.swap_vert_rounded,
          title: 'Sort picker',
          about: 'Fits content, drags to full height',
          open: widget.onSort,
        ),
        (
          slug: 'fit-only',
          icon: Icons.short_text_rounded,
          title: 'Fit to content',
          about: 'A single detent with no button',
          open: showFitOnlySheet,
        ),
        (
          slug: 'footer',
          icon: Icons.delete_outline_rounded,
          title: 'Delete confirmation',
          about: 'Footer buttons, disabled action',
          open: showDeleteSheet,
        ),
        (
          slug: 'locked',
          icon: Icons.lock_outline_rounded,
          title: 'Must answer',
          about: 'No swipe, barrier tap or close',
          open: showLockedSheet,
        ),
      ],
    ),
    (
      'Content & scrolling',
      [
        (
          slug: 'three-detents',
          icon: Icons.toll_rounded,
          title: 'Token list',
          about: 'Three detents, opens at half',
          open: showTokensSheet,
        ),
        (
          slug: 'long-fit',
          icon: Icons.checklist_rounded,
          title: 'Taller than the screen',
          about: 'A fit detent that starts to scroll',
          open: showLongSheet,
        ),
        (
          slug: 'large-list',
          icon: Icons.receipt_long_rounded,
          title: 'Full-height list',
          about: 'Scrolling hands off to the sheet',
          open: showActivitySheet,
        ),
        (
          slug: 'grow',
          icon: Icons.unfold_more_rounded,
          title: 'Live resizing',
          about: 'The sheet follows its content',
          open: showGuestsSheet,
        ),
      ],
    ),
    (
      'Forms & state',
      [
        (
          slug: 'live-cta',
          icon: Icons.pin_outlined,
          title: 'Number picker',
          about: 'Header action and live button',
          open: showNumberSheet,
        ),
        (
          slug: 'form',
          icon: Icons.person_outline_rounded,
          title: 'Profile form',
          about: 'Keyboard avoidance, drag to hide',
          open: showProfileSheet,
        ),
        (
          slug: 'form-autofocus',
          icon: Icons.keyboard_outlined,
          title: 'Quick add',
          about: 'Opens with the keyboard up',
          open: showNewItemSheet,
        ),
      ],
    ),
    (
      'Flows',
      [
        (
          slug: 'paged',
          icon: Icons.layers_outlined,
          title: 'Paged checkout',
          about: 'Three pages inside one sheet',
          open: showCheckoutSheet,
        ),
      ],
    ),
    (
      'Chrome',
      [
        (
          slug: 'dark',
          icon: Icons.dark_mode_outlined,
          title: 'Dark sheet',
          about: 'Charcoal chrome in any app theme',
          open: showDarkSheet,
        ),
        (
          slug: 'no-chrome',
          icon: Icons.crop_square_rounded,
          title: 'Bare sheet',
          about: 'No handle, title or close button',
          open: showBareSheet,
        ),
        (
          slug: 'branded',
          icon: Icons.palette_outlined,
          title: 'Custom brand',
          about: 'Its own colours, radius and button',
          open: showBrandedSheet,
        ),
      ],
    ),
  ];

  Widget _row(_Demo demo) {
    Widget row = Builder(
      builder: (context) => _DemoRow(
        key: ValueKey('demo-${demo.slug}'),
        demo: demo,
        onTap: () => _open(context, demo.open),
      ),
    );
    // The branded sheet reads its theme from here, not from the app.
    if (demo.slug == 'branded') row = BrandedTheme(child: row);
    return row;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final dark = theme.brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + MediaQuery.paddingOf(context).bottom),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(header: true, child: Text('Bubbles', style: text.headlineLarge)),
                      ),
                      IconButton(
                        tooltip: dark ? 'Switch to light theme' : 'Switch to dark theme',
                        onPressed: () => widget.onToggleTheme(theme.brightness),
                        icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                      ),
                    ],
                  ),
                  Text(
                    'iOS-style bottom sheets for Flutter. Tap one, then drag it.',
                    style: text.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  for (final (title, demos) in _sections) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                      child: Semantics(
                        header: true,
                        child: Text(title, style: text.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
                      ),
                    ),
                    Group(
                      color: theme.colorScheme.surfaceContainerLow,
                      dividerIndent: 64,
                      children: [for (final demo in demos) _row(demo)],
                    ),
                  ],
                  const SizedBox(height: 16),
                  ValueListenableBuilder<String?>(
                    valueListenable: _result,
                    builder: (context, value, _) {
                      if (value == null) return const SizedBox.shrink();
                      // A dismissal pops null: kept for the integration
                      // suite, but not worth showing.
                      return Opacity(
                        opacity: value == 'result: null' ? 0 : 1,
                        child: Text(
                          value,
                          key: const ValueKey('last-result'),
                          textAlign: TextAlign.center,
                          style: text.bodySmall,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DemoRow extends StatelessWidget {
  const _DemoRow({required this.demo, required this.onTap, super.key});

  final _Demo demo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // One node per row, announced as a button with its title and subtitle.
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          highlightColor: theme.colorScheme.onSurface.withValues(alpha: 0.07),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                IconTile(demo.icon),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(demo.title, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(demo.about, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, size: 22, color: theme.colorScheme.outline),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
