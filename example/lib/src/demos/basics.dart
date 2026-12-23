import 'package:bubbles_sheet/bubbles_sheet.dart';
import 'package:bubbles_sheet_example/src/theme.dart';
import 'package:bubbles_sheet_example/src/widgets.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

const EdgeInsets _bodyPadding = EdgeInsets.fromLTRB(20, 4, 20, 20);

/// An icon beside a short message.
class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.textKey});

  final IconData icon;
  final String text;
  final Key? textKey;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconTile(icon, size: 44),
        const SizedBox(width: 14),
        Expanded(
          child: Text(text, key: textKey, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    );
  }
}

Future<void> showFitOnlySheet(BuildContext context) {
  return showBubblesSheet<void>(
    context,
    title: 'Fit only',
    dark: isDark(context),
    detents: const [BubblesSheetDetent.fit],
    builder: (context) => const SingleChildScrollView(
      padding: _bodyPadding,
      child: _Message(
        icon: Icons.cloud_done_outlined,
        text: 'Your changes are saved. There is nothing else to do here.',
        textKey: ValueKey('fit-only-text'),
      ),
    ),
  );
}

/// A footer replaces the single pinned button when a sheet needs two.
Future<bool?> showDeleteSheet(BuildContext context) {
  return showBubblesSheet<bool>(
    context,
    title: 'Delete item',
    dark: isDark(context),
    trailingAction: const BubblesSheetAction(label: 'Edit', onTap: null, enabled: false),
    footer: Builder(
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('footer-cancel'),
                // The footer is themed for the sheet, the button for the app.
                style: OutlinedButton.styleFrom(foregroundColor: colors.onSurface),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                key: const ValueKey('footer-delete'),
                style: FilledButton.styleFrom(backgroundColor: colors.error, foregroundColor: colors.onError),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Delete'),
              ),
            ),
          ],
        );
      },
    ),
    builder: (context) => const SingleChildScrollView(
      padding: _bodyPadding,
      child: _Message(
        icon: Icons.delete_outline_rounded,
        text: '"Weekend in the hills" and its 24 photos will be removed. This cannot be undone.',
        textKey: ValueKey('footer-text'),
      ),
    ),
  );
}

/// Only the button closes this one.
Future<void> showLockedSheet(BuildContext context) {
  return showBubblesSheet<void>(
    context,
    title: 'Locked',
    dark: isDark(context),
    barrierDismissible: false,
    swipeDismissible: false,
    showCloseButton: false,
    primaryCta: BubblesSheetCta(title: 'Close', onTap: () => Navigator.of(context).pop()),
    builder: (context) => const SingleChildScrollView(
      padding: _bodyPadding,
      child: _Message(
        icon: Icons.lock_outline_rounded,
        text: 'Swiping and tapping outside do nothing. Use the button below.',
        textKey: ValueKey('locked-text'),
      ),
    ),
  );
}

/// The sheet is dark whatever the app is, so its body brings the dark theme.
/// Done stays disabled until an option is picked.
Future<void> showDarkSheet(BuildContext context) {
  const options = ['Value · high to low', 'Value · low to high', 'Name · A to Z'];
  final selected = ValueNotifier<int?>(null);
  return showBubblesSheet<void>(
    context,
    title: 'Sort by',
    dark: true,
    primaryCtaListenable: selected,
    primaryCtaBuilder: (context) => BubblesSheetCta(
      title: 'Done',
      enabled: selected.value != null,
      onTap: selected.value == null ? null : () => Navigator.of(context).pop(),
    ),
    builder: (context) => DisposeWithSheet(
      notifiers: [selected],
      child: Theme(
        data: exampleTheme(Brightness.dark),
        child: Material(
          type: MaterialType.transparency,
          child: ValueListenableBuilder<int?>(
            valueListenable: selected,
            builder: (context, value, _) => SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, option) in options.indexed)
                    ListTile(
                      key: ValueKey('dark-option-$i'),
                      title: Text(option),
                      selected: value == i,
                      selectedColor: Theme.of(context).colorScheme.onSurface,
                      trailing: value == i ? Icon(Icons.check_rounded, color: accentInk(context)) : null,
                      onTap: () => selected.value = i,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> showBareSheet(BuildContext context) {
  return showBubblesSheet<void>(
    context,
    dark: isDark(context),
    showDragHandle: false,
    showCloseButton: false,
    builder: (context) => const SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: _Message(
        icon: Icons.notifications_none_rounded,
        text: 'No handle, title or close button. Tap outside or swipe down to dismiss.',
        textKey: ValueKey('no-chrome-text'),
      ),
    ),
  );
}
