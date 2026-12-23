import 'package:bubbles_sheet/bubbles_sheet.dart';
import 'package:bubbles_sheet_example/src/theme.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

const Color _pine = Color(0xFF1F5C46);
const Color _mint = Color(0xFF9BD3B8);

/// Gives the sheets opened below it their own palette, corner radius and
/// button, leaving the rest of the app alone.
class BrandedTheme extends StatelessWidget {
  const BrandedTheme({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final brand = BubblesSheetThemeData(
      light: BubblesSheetPalette.cream.copyWith(
        surface: const Color(0xFFF1F6F2),
        title: const Color(0xFF10261D),
        dragHandle: const Color(0xFFBCD0C4),
        closeButtonBackground: const Color(0xFFDDEAE1),
        closeButtonIcon: const Color(0xFF10261D),
      ),
      dark: BubblesSheetPalette.charcoal.copyWith(
        surface: const Color(0xFF12201A),
        title: const Color(0xFFE9F5EE),
        closeButtonBackground: const Color(0xFF1F342A),
        closeButtonIcon: const Color(0xFFE9F5EE),
      ),
      metrics: const BubblesSheetMetrics(topRadius: 18, maxWidth: 640),
      ctaBuilder: _brandButton,
    );
    return Theme(
      data: Theme.of(context).copyWith(extensions: [brand]),
      child: child,
    );
  }
}

Widget _brandButton(BuildContext context, BubblesSheetCta cta) {
  // The pinned button's theme carries the sheet's brightness, not the app's.
  final dark = Theme.of(context).colorScheme.brightness == Brightness.dark;
  return SizedBox(
    width: double.infinity,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: dark ? _mint : _pine,
        foregroundColor: dark ? const Color(0xFF0C1F17) : Colors.white,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: cta.enabled ? cta.onTap : null,
      child: Text(cta.title),
    ),
  );
}

/// [context] must be below [BrandedTheme].
Future<bool?> showBrandedSheet(BuildContext context) {
  const perks = [
    (Icons.map_outlined, 'Every marked trail', 'Offline maps included'),
    (Icons.cabin_outlined, 'Hut bookings', 'Up to five nights a season'),
    (Icons.wb_sunny_outlined, 'Morning conditions', 'Weather and closures at 6 am'),
  ];
  return showBubblesSheet<bool>(
    context,
    title: 'Season pass',
    dark: isDark(context),
    primaryCta: BubblesSheetCta(title: 'Reserve pass', onTap: () => Navigator.of(context).pop(true)),
    builder: (context) => SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (icon, title, about) in perks)
            ListTile(
              leading: Icon(icon, color: isDark(context) ? _mint : _pine),
              title: Text(title),
              subtitle: Text(about),
            ),
        ],
      ),
    ),
  );
}
