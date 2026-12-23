import 'package:bubbles_sheet/bubbles_sheet.dart';
import 'package:bubbles_sheet_example/src/gallery.dart';
import 'package:bubbles_sheet_example/src/theme.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

void main() => runApp(const ExampleApp());

/// Sheet chrome for the whole app. Every field has a default, so registering
/// this is optional. Here it darkens the header action for contrast on cream and
/// keeps sheets a centred card on wide screens. Bottom corners follow the
/// display's own radius without any setup.
final sheetTheme = BubblesSheetThemeData(
  light: BubblesSheetPalette.cream.copyWith(action: const Color(0xFF9C4126), disabledAction: const Color(0xFF6B6861)),
  metrics: const BubblesSheetMetrics(maxWidth: 640),
);

/// The smallest useful sheet: a title, a body and a pinned button. It returns
/// whatever the sheet is popped with, or null when it is dismissed.
Future<String?> showSortSheet(BuildContext context) {
  const options = ['Value · high to low', 'Value · low to high', 'Name · A to Z'];
  var selected = 0;
  return showBubblesSheet<String>(
    context,
    title: 'Sort by',
    // Names the route for navigator observers and analytics.
    routeSettings: const RouteSettings(name: 'sort'),
    // A sheet does not follow the app's brightness by itself.
    dark: Theme.of(context).brightness == Brightness.dark,
    primaryCtaBuilder: (context) => BubblesSheetCta(
      title: 'Done',
      onTap: () => Navigator.of(context).pop(options[selected]),
    ),
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, option) in options.indexed)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(option),
                selected: i == selected,
                selectedColor: Theme.of(context).colorScheme.onSurface,
                trailing: i == selected ? Icon(Icons.check_rounded, color: accentInk(context)) : null,
                onTap: () => setState(() => selected = i),
              ),
          ],
        ),
      ),
    ),
  );
}

class ExampleApp extends StatefulWidget {
  const ExampleApp({super.key});

  @override
  State<ExampleApp> createState() => _ExampleAppState();
}

class _ExampleAppState extends State<ExampleApp> {
  ThemeMode _mode = ThemeMode.system;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'bubbles_sheet',
      debugShowCheckedModeBanner: false,
      themeMode: _mode,
      theme: exampleTheme(Brightness.light).copyWith(extensions: [sheetTheme]),
      darkTheme: exampleTheme(Brightness.dark).copyWith(extensions: [sheetTheme]),
      home: Gallery(
        onSort: showSortSheet,
        onToggleTheme: (current) => setState(
          () => _mode = current == Brightness.dark ? ThemeMode.light : ThemeMode.dark,
        ),
      ),
    );
  }
}
