import 'package:bubbles_sheet/bubbles_sheet.dart';
import 'package:bubbles_sheet_example/src/widgets.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

typedef _Plan = ({String name, String about, String price, IconData icon});

const List<_Plan> _plans = [
  (name: 'Solo', about: 'One person, three projects', price: r'$4 / month', icon: Icons.person_outline_rounded),
  (name: 'Team', about: 'Up to ten people', price: r'$12 / month', icon: Icons.group_outlined),
  (name: 'Studio', about: 'Unlimited people and projects', price: r'$29 / month', icon: Icons.apartment_rounded),
];

/// One sheet, three pages. The route owns its `SheetController`, so there is
/// nothing to clean up here.
Future<void> showCheckoutSheet(BuildContext context) {
  return showBubblesPagedSheet<void>(
    context,
    dark: Theme.of(context).brightness == Brightness.dark,
    routeSettings: const RouteSettings(name: 'checkout'),
    builder: (_) => const _Choose(),
  );
}

void _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(PagedSheetRoute<void>(builder: (_) => page));

/// The header and content of one page. Pages size to their content.
class _Page extends StatelessWidget {
  const _Page({required this.header, required this.children});

  final BubblesPagedSheetHeader header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Choose extends StatelessWidget {
  const _Choose();

  @override
  Widget build(BuildContext context) {
    return _Page(
      header: const BubblesPagedSheetHeader(title: 'Choose', showClose: true),
      children: [
        Group(
          dividerIndent: 70,
          children: [
            for (final (i, plan) in _plans.indexed)
              ListTile(
                key: ValueKey('paged-row-$i'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                leading: IconTile(plan.icon, size: 40),
                title: Text(plan.name),
                subtitle: Text('${plan.price} · ${plan.about}'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _push(context, _Details(plan)),
              ),
          ],
        ),
      ],
    );
  }
}

class _Details extends StatelessWidget {
  const _Details(this.plan);

  final _Plan plan;

  @override
  Widget build(BuildContext context) {
    return _Page(
      header: const BubblesPagedSheetHeader(title: 'Details', showBack: true),
      children: [
        const Group(
          children: [
            TextField(
              key: ValueKey('paged-field-0'),
              decoration: InputDecoration(labelText: 'Name on the receipt'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const ValueKey('paged-next'),
          onPressed: () => _push(context, _Confirm(plan)),
          child: const Text('Next'),
        ),
      ],
    );
  }
}

class _Confirm extends StatelessWidget {
  const _Confirm(this.plan);

  final _Plan plan;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(child: Text(label, style: text.bodyMedium)),
          Text(value, style: text.titleMedium),
        ],
      ),
    );
    return _Page(
      header: const BubblesPagedSheetHeader(title: 'Confirm', showBack: true),
      children: [
        Group(
          children: [
            line('Plan', plan.name),
            line('Price', plan.price),
            line('Due today', r'$0.00'),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'A demo: nothing is charged.',
          textAlign: TextAlign.center,
          style: text.bodySmall,
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const ValueKey('paged-done'),
          onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
