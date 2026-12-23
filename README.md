# bubbles_sheet

Pill-shouldered, iOS-26-style modal bottom sheets for Flutter, built on
[`smooth_sheets`](https://pub.dev/packages/smooth_sheets).

| Content-sized | Three detents | Header action + live CTA | Dark chrome |
| --- | --- | --- | --- |
| <img src="https://raw.githubusercontent.com/LiquidatorCoder/bubbles_sheet/main/doc/screenshots/01-fit.png" width="200" alt="A content-sized sheet titled Sort by, floating above a dimmed screen with a pill Done button pinned to the bottom"> | <img src="https://raw.githubusercontent.com/LiquidatorCoder/bubbles_sheet/main/doc/screenshots/02-detents.png" width="200" alt="A half-height sheet titled Tokens showing a scrolling list"> | <img src="https://raw.githubusercontent.com/LiquidatorCoder/bubbles_sheet/main/doc/screenshots/03-action.png" width="200" alt="A sheet titled Pick a number with a Clear action in the header and an Apply button that enables once a number is chosen"> | <img src="https://raw.githubusercontent.com/LiquidatorCoder/bubbles_sheet/main/doc/screenshots/04-dark.png" width="200" alt="The same sheet chrome rendered in the dark palette"> |

Every sheet gets the same chrome — a grab handle, a leading close button, a
centered title, an optional trailing text or icon action, and a primary CTA that stays
pinned to the bottom while the body scrolls. The sheet floats on an inset above
a dimmed barrier — at partial detents like `medium` too — and as you drag it
toward its largest detent the inset lerps away and the bottom corners grow into
the device's own screen radius, so the curve continues into the bezel instead of
cutting across it.

## Usage

```dart
final picked = await showBubblesSheet<String>(
  context,
  title: 'Sort by',
  builder: (context) => const SortOptions(),
);
```

Detents default to `[fit, large]` — content-sized to start, draggable to nearly
full screen. Pass your own to change that:

```dart
showBubblesSheet<void>(
  context,
  title: 'Pick a token',
  detents: const [BubblesSheetDetent.medium, BubblesSheetDetent.large],
  builder: (context) => const TokenList(),
);
```

### A sticky CTA that depends on the body's state

The CTA renders in the chrome, outside the body, so state both of them read
belongs above the sheet. Hand it a `Listenable` and only the CTA rebuilds:

```dart
final pending = ValueNotifier<int>(current);
await showBubblesSheet<int>(
  context,
  title: 'Max slippage',
  primaryCtaListenable: pending,
  primaryCtaBuilder: (context) => BubblesSheetCta(
    title: 'Set ${pending.value}bps',
    enabled: pending.value != current,
    onTap: () => Navigator.of(context).pop(pending.value),
  ),
  builder: (_) => SlippagePicker(onChanged: (v) => pending.value = v),
);
```

The future completes when the sheet is popped, while it is still animating out.
Dispose anything the body still uses, a `TextEditingController` above all, with
the widget that owns it, not in the future's `whenComplete`.

### A trailing header action

The slot opposite the close button, for a secondary action that doesn't commit
the sheet:

```dart
trailingAction: BubblesSheetAction(
  label: 'Clear',
  onTap: () => draft.value = Filters.none,
),
```

Give it an `icon` and the slot draws a circular icon button the same size as the
close button instead. `label` stays required: it becomes the screen-reader label
and the tooltip.

```dart
trailingAction: BubblesSheetAction(
  label: 'Show people',
  icon: Icons.people_outline,
  onTap: showPeople,
),
```

To draw that button with your own component, set
`BubblesSheetThemeData.actionIconBuilder`; it receives a `BubblesSheetActionIcon`
and the same tight slot the close button gets.

## Theming

Every colour, measurement, icon, haptic and the CTA widget itself come from
`BubblesSheetThemeData`, registered as a `ThemeExtension`. It has working
defaults for everything, so the package renders correctly with no wiring at all
— register it only to override:

```dart
MaterialApp(
  theme: ThemeData.light().copyWith(
    extensions: [
      BubblesSheetThemeData(
        light: BubblesSheetPalette.cream.copyWith(action: myBrandCoral),
        titleStyle: myTitleStyle,
        closeIcon: PhosphorIconsBold.x,
        ctaBuilder: (context, cta) => MyPillButton(label: cta.title, onTap: cta.onTap),
        haptics: BubblesSheetHaptics(
          onPresent: HapticFeedback.lightImpact,
          onDismiss: HapticFeedback.selectionClick,
        ),
      ),
    ],
  ),
)
```

Sheets follow the theme at the call site, so a local `Theme` around one screen
restyles only the sheets opened from it.

Two things are worth calling out:

**Haptics are hooks, not calls.** The package never invokes `HapticFeedback`
itself, so it can't fire a buzz an app's own "haptics off" setting has disabled.
Wire `BubblesSheetHaptics` to whatever façade you already have.

**The flush corners need no setup, on iOS or Android.** The radius comes from
the display: `FlutterView.displayCornerRadii` where `dart:ui` provides it
(Android API 31+), and otherwise
[`screen_corner_radius`](https://pub.dev/packages/screen_corner_radius), which
this package depends on so you don't have to wire it up.

Two consequences worth knowing:

- **This is a plugin package**, so it supports **Android and iOS only**. On web
  or desktop the lookup simply yields `0` and the corners square off.
- On iOS there is no public API for the screen radius, so `screen_corner_radius`
  reads a private `UIScreen` property by key. That is a normal, widely-used
  technique, but it is Apple-private, and shipping it is your call — pass
  `deviceCornerRadius` yourself if you would rather not.

Override it any time you want a particular curve, or a fixed one in a test:

```dart
metrics: BubblesSheetMetrics(deviceCornerRadius: 44),
```

An explicit value always wins. Passing `0` squares the bottom edge off.

The lookup is a platform channel, so it resolves just after startup. A sheet
opened in that window paints square corners for a frame and then repaints with
the real curve; call `BubblesDeviceCornerRadius.ensureResolved()` during startup
if you want the answer ready before the first sheet.

### Tablets and landscape

A sheet fills the width by default. Cap it to get a centred card, which then
stays floating at every detent:

```dart
metrics: BubblesSheetMetrics(maxWidth: 640),
```

## Paged sheets

Multi-page flows use `showBubblesPagedSheet`, which wraps `smooth_sheets`'
`PagedSheet` in the same chrome, spring, swipe-dismiss and lifecycle as
`showBubblesSheet`:

```dart
showBubblesPagedSheet<void>(
  context,
  builder: (_) => const ChoosePage(),
);

// Inside ChoosePage, push inner pages with smooth_sheets' PagedSheetRoute:
Navigator.of(context).push(
  PagedSheetRoute<void>(builder: (_) => const DetailsPage()),
);
```

Pass `dark: true` for the dark palette; the header widgets follow it.

Give each page a `BubblesPagedSheetHeader`: its close button dismisses the
whole sheet (whichever navigator it was pushed on) and, on inner pages, a back
button pops one page. Dismiss the sheet from your own widgets by popping the
navigator it was pushed on, not the inner one. Android's back button goes back
one page, and closes the sheet from the first. `maybePop` on that outer
navigator does the same, so use `pop` to close the sheet from an inner page.

The pieces are still exported for custom compositions —
`BubblesPagedSheetViewport`, `BubblesPagedSheetSurface` and the header widgets.
If you assemble your own `ModalSheetRoute` with them, own the `SheetController`
on the route and dispose it when the route is disposed, never in the route
future's `whenComplete`: the future completes at pop, while the sheet is still
on screen exiting, and a controller disposed there throws "A SheetController
was used after being disposed." `smooth_sheets` is re-exported from
`package:bubbles_sheet/bubbles_sheet.dart`, so those flows need one import
rather than two.

## Using with go_router / pages

`BubblesSheetPage` is a `Page`, so the same sheet works in a declarative
navigator. With `go_router`, return it from `pageBuilder`:

```dart
GoRoute(
  path: '/groups/:id/share',
  pageBuilder: (context, state) => BubblesSheetPage<void>(
    key: state.pageKey,
    name: state.name,
    title: 'Share',
    builder: (_) => const ShareBody(),
  ),
),
```

Closing the sheet (close button, barrier, swipe) pops the route and the router
removes the page.

A later page with the same key (or both unkeyed) updates the open sheet in
place: the title, CTA, trailing action, footer, `dark`, barrier and swipe flags
and the `builder` all follow the latest page. `detents`, `initialDetent` and
`dismissKeyboardOnDrag` are fixed while the sheet is open; give the page a new
key to change them.

`canPop` and `onPopInvoked` work as on any `Page`, and block the close button
as well as the swipe and the barrier. Use them to guard unsaved edits:

```dart
BubblesSheetPage<void>(
  canPop: false,
  onPopInvoked: (didPop, result) { if (!didPop) confirmDiscard(); },
  builder: (_) => const EditBody(),
)
```

## Notes

`dark: true` selects `BubblesSheetThemeData.dark` explicitly — it does not read
the ambient `Theme` brightness. A sheet is often deliberately inverted against
the screen behind it, so the choice stays at the call site.

## Accessibility

- A sheet is its own screen-reader scope, named by its title. The grabber is a
  "Sheet grabber" button: its increase and decrease actions step between
  detents, and it offers dismiss only when `swipeDismissible` is on.
- Close, back and barrier labels come from `MaterialLocalizations`. Set
  `BubblesSheetThemeData.labels` to translate the grabber or override any of
  them.
- Every control works from a hardware keyboard, and Reduce Motion swaps the
  slide for a fade.
