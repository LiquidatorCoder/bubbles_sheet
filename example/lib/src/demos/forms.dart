import 'package:bubbles_sheet/bubbles_sheet.dart';
import 'package:bubbles_sheet_example/src/theme.dart';
import 'package:bubbles_sheet_example/src/widgets.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

const EdgeInsets _bodyPadding = EdgeInsets.fromLTRB(20, 8, 20, 8);

/// The header action, the body and the pinned button share one notifier.
Future<int?> showNumberSheet(BuildContext context) {
  final count = ValueNotifier<int>(0);
  return showBubblesSheet<int>(
    context,
    title: 'Pick a number',
    dark: isDark(context),
    trailingAction: BubblesSheetAction(label: 'Clear', onTap: () => count.value = 0),
    primaryCtaListenable: count,
    primaryCtaBuilder: (context) => BubblesSheetCta(
      title: count.value == 0 ? 'Pick one' : 'Apply ${count.value}',
      enabled: count.value != 0,
      onTap: count.value == 0 ? null : () => Navigator.of(context).pop(count.value),
    ),
    builder: (context) => DisposeWithSheet(
      notifiers: [count],
      child: SingleChildScrollView(
        padding: _bodyPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('How many seats do you need?', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            ValueListenableBuilder<int>(
              valueListenable: count,
              builder: (context, value, _) => Row(
                spacing: 8,
                children: [
                  for (var i = 1; i <= 6; i++)
                    Expanded(
                      child: _NumberChip(
                        key: ValueKey('live-cta-chip-$i'),
                        number: i,
                        selected: value == i,
                        onTap: () => count.value = i,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _NumberChip extends StatelessWidget {
  const _NumberChip({required this.number, required this.selected, required this.onTap, super.key});

  final int number;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? colors.primary : colors.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Center(
                child: Text(
                  '$number',
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(color: selected ? colors.onPrimary : colors.onSurface),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showProfileSheet(BuildContext context) {
  final name = TextEditingController();
  final email = TextEditingController();
  final note = TextEditingController();
  final details = TextEditingController();
  return showBubblesSheet<void>(
    context,
    title: 'Profile',
    dark: isDark(context),
    dismissKeyboardOnDrag: true,
    primaryCtaListenable: name,
    primaryCtaBuilder: (context) => BubblesSheetCta(
      title: 'Save',
      enabled: name.text.isNotEmpty,
      onTap: name.text.isEmpty ? null : () => Navigator.of(context).pop(),
    ),
    builder: (context) => DisposeWithSheet(
      notifiers: [name, email, note, details],
      child: SingleChildScrollView(
        padding: _bodyPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Group(
              children: [
                TextField(
                  key: const ValueKey('form-field-0'),
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                TextField(
                  key: const ValueKey('form-field-1'),
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Group(
              children: [
                TextField(
                  key: const ValueKey('form-field-2'),
                  controller: note,
                  decoration: const InputDecoration(labelText: 'Note'),
                ),
                TextField(
                  key: const ValueKey('form-field-3'),
                  controller: details,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Details', alignLabelWithHint: true),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showNewItemSheet(BuildContext context) {
  return showBubblesSheet<void>(
    context,
    title: 'New item',
    dark: isDark(context),
    detents: const [BubblesSheetDetent.fit],
    primaryCta: BubblesSheetCta(title: 'Add', onTap: () => Navigator.of(context).pop()),
    builder: (context) => const SingleChildScrollView(
      padding: _bodyPadding,
      child: Group(
        children: [
          TextField(
            key: ValueKey('form-autofocus-field-0'),
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Item'),
          ),
        ],
      ),
    ),
  );
}
