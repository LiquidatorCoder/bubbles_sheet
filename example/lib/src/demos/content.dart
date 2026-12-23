import 'package:bubbles_sheet/bubbles_sheet.dart';
import 'package:bubbles_sheet_example/src/theme.dart';
import 'package:bubbles_sheet_example/src/widgets.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

const List<String> _tokens = [
  'Amber', 'Basalt', 'Cobalt', 'Dune', 'Ember', 'Fern', 'Granite', 'Harbor', 'Indigo', 'Juniper', //
  'Kelp', 'Lichen', 'Marble', 'Nimbus', 'Ochre', 'Pebble', 'Quartz', 'Reef', 'Slate', 'Tundra',
  'Umber', 'Verdant', 'Willow', 'Xenon', 'Yarrow', 'Zephyr', 'Agate', 'Birch', 'Clover', 'Delta',
  'Elm', 'Flint', 'Glacier', 'Heather', 'Iris', 'Jasper', 'Kestrel', 'Lagoon', 'Mesa', 'Nectar',
];

/// Dark enough to carry white initials.
const List<Color> _avatarColors = [
  Color(0xFF9C4126),
  Color(0xFF2F6B4F),
  Color(0xFF3B5B8C),
  Color(0xFF6D4C8C),
  Color(0xFF7A5B12),
  Color(0xFF1F6670),
];

Future<void> showTokensSheet(BuildContext context) {
  return showBubblesSheet<void>(
    context,
    title: 'Tokens',
    dark: isDark(context),
    detents: const [BubblesSheetDetent.fit, BubblesSheetDetent.medium, BubblesSheetDetent.large],
    initialDetent: BubblesSheetDetent.medium,
    builder: (context) => ListView.builder(
      shrinkWrap: true,
      itemCount: _tokens.length,
      itemBuilder: (context, i) {
        final name = _tokens[i];
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: _avatarColors[i % _avatarColors.length],
            foregroundColor: Colors.white,
            child: Text(name[0], textScaler: TextScaler.noScaling),
          ),
          title: Text(name),
          subtitle: Row(
            children: [
              Flexible(child: Text('Token $i', overflow: TextOverflow.ellipsis)),
              Text(' · ${name.substring(0, 3).toUpperCase()}'),
            ],
          ),
          trailing: Text(
            '\$${((i * 37 % 211) + 1.25 + i % 4 * 0.2).toStringAsFixed(2)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        );
      },
    ),
  );
}

/// More rows than the screen holds: the fit detent gives way to scrolling.
Future<void> showLongSheet(BuildContext context) {
  const items = [
    'Passport', 'Boarding pass', 'Wallet', 'Phone charger', 'Power adapter', 'Headphones', 'Sunglasses', //
    'Sunscreen', 'Toothbrush', 'Toothpaste', 'Shampoo', 'Razor', 'Medication', 'T-shirts', 'Trousers',
    'Sweater', 'Rain jacket', 'Socks', 'Underwear', 'Sleepwear', 'Walking shoes', 'Sandals', 'Swimwear',
    'Water bottle', 'Snacks', 'Notebook', 'Pen', 'Camera', 'Travel pillow', 'House keys',
  ];
  return showBubblesSheet<void>(
    context,
    title: 'Long content',
    dark: isDark(context),
    builder: (context) => SingleChildScrollView(
      child: Column(
        children: [
          for (final (i, item) in items.indexed)
            ListTile(
              key: ValueKey('long-fit-row-$i'),
              leading: Icon(Icons.radio_button_unchecked_rounded, color: Theme.of(context).colorScheme.outline),
              title: Text(item),
            ),
        ],
      ),
    ),
  );
}

/// A lazy list at full height. Pull down from its top to move the sheet.
Future<void> showActivitySheet(BuildContext context) {
  const entries = [
    (Icons.local_cafe_outlined, 'Coffee beans', 14.50),
    (Icons.directions_bus_outlined, 'Bus pass', 32.00),
    (Icons.local_grocery_store_outlined, 'Groceries', 58.20),
    (Icons.menu_book_outlined, 'Bookshop', 21.99),
    (Icons.local_florist_outlined, 'Flowers', 18.00),
    (Icons.restaurant_outlined, 'Dinner', 46.75),
    (Icons.build_outlined, 'Bike repair', 27.40),
  ];
  return showBubblesSheet<void>(
    context,
    title: 'Large list',
    dark: isDark(context),
    initialDetent: BubblesSheetDetent.large,
    builder: (context) => ListView.builder(
      key: const ValueKey('large-list-list'),
      itemCount: 100,
      itemBuilder: (context, i) {
        final (icon, label, amount) = entries[i % entries.length];
        final day = i ~/ 3;
        return ListTile(
          key: ValueKey('large-list-row-$i'),
          leading: IconTile(icon, size: 40),
          title: Text(label),
          subtitle: Text(switch (day) {
            0 => 'Today',
            1 => 'Yesterday',
            _ => '$day days ago',
          }),
          trailing: Text('\$${amount.toStringAsFixed(2)}', style: Theme.of(context).textTheme.titleMedium),
        );
      },
    ),
  );
}

Future<void> showGuestsSheet(BuildContext context) {
  return showBubblesSheet<void>(
    context,
    title: 'Growing content',
    dark: isDark(context),
    builder: (context) => const _Guests(),
  );
}

class _Guests extends StatefulWidget {
  const _Guests();

  @override
  State<_Guests> createState() => _GuestsState();
}

class _GuestsState extends State<_Guests> {
  int _rows = 2;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 12,
            alignment: WrapAlignment.center,
            children: [
              TextButton.icon(
                key: const ValueKey('grow-add'),
                onPressed: () => setState(() => _rows++),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add row'),
              ),
              TextButton.icon(
                key: const ValueKey('grow-remove'),
                onPressed: _rows == 0 ? null : () => setState(() => _rows--),
                icon: const Icon(Icons.remove_rounded),
                label: const Text('Remove row'),
              ),
            ],
          ),
          for (var i = 0; i < _rows; i++)
            ListTile(
              key: ValueKey('grow-row-$i'),
              leading: const IconTile(Icons.person_outline_rounded, size: 40),
              title: Text('Guest ${i + 1}'),
              subtitle: Text(i == 0 ? 'Host' : 'Invited'),
            ),
        ],
      ),
    );
  }
}
