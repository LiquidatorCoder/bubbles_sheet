## 0.10.1

- The grabber's screen-reader area is at least 48 by 48. It became tappable in
  0.9.0 but was only as large as the pill, 36 by 4, so it was hard to find by
  touch and failed Apple's and Android's tap target guidelines in an app's own
  tests. It lies behind the header's buttons and the content, which keep their
  own touches, and is still read before them. The pill looks the same.

## 0.10.0

- Content that animates its own height inside a `fit` sheet finishes on time.
  Once a sheet is taller than about 60% of the screen, its floating inset
  follows its height, and the inset used to set the content's width too. Every
  frame of an `AnimatedSize` in the body was therefore laid out at a new width,
  which restarts it: a 220 ms resize could take more than a second and a half,
  and anything else that animates towards a measured size, such as the thumb of
  a segmented control, lagged the same way. A sheet with a `fit` detent now
  lays its content out at the floating width at every height. Only the painted
  surface widens as the sheet nears the screen edges.
- As a result, the content of a tall `fit` sheet is narrower than before, by up
  to `BubblesSheetMetrics.inset` on each side, and text in it no longer rewraps
  while the sheet changes height. Content that ran to the sheet's own edges
  keeps that small margin when the sheet is flush. A sheet that
  `BubblesSheetMetrics.maxWidth` keeps floating has no such inset to follow, and
  its content is as wide as before. A tap just outside the rounded corners of a
  `fit` sheet now reaches the barrier, like one in the margin beside it. Sheets
  without a `fit` detent and paged sheets are unchanged.

## 0.9.0

Nothing here changes a call you already make: every addition is optional.

**Fixed**

- Android's back button steps back through a paged sheet. It used to close the
  whole sheet from any page, losing the steps already filled in. The barrier, a
  swipe and the header's close button still close the sheet from every page,
  and a page's own `PopScope` is respected.
- A sheet at `large` keeps its rounded corners while the keyboard is up. It
  floats above the keyboard there, but was drawn with the square bottom
  corners of a sheet resting on the screen edge.
- Long labels fit. A long CTA title ran off both ends of the pill, and a long
  trailing action squeezed the sheet's title down to nothing. The CTA now wraps
  to two lines and grows with large text; the trailing action is cut short.
  Header text stops growing where it would no longer fit its row.
- A paged sheet whose first page is narrower than the sheet no longer fails an
  assertion when it opens.
- A sheet opened under a local `Theme` uses that theme, as `showDialog` does.
  Before, only the present haptic did.
- A `primaryCtaBuilder` that returns null leaves no gap where the button was.

**Accessibility**

- Screen readers treat a sheet as a screen of its own and announce its title
  when it opens. The CTA and the trailing action are read once instead of
  twice, the paged sheet's back button has a name, and its grabber works like
  the modal sheet's. Close, back and barrier labels follow the app's language;
  the new `BubblesSheetLabels` sets the rest.
- The close button, header actions and CTA can be reached and pressed from a
  hardware keyboard.
- On Flutter 3.44 a screen reader's focus boxes line up with the sheet once it
  has opened. They could stay where the opening animation had last put them.
- With Reduce Motion on, a sheet fades in and out in place. A sheet you drag
  still follows your finger.

**Look and motion**

- The CTA and footer stay at the bottom of the sheet when a short one is pulled
  up to `large`. They used to stop under the body, halfway up an empty sheet.
- Buttons respond to touch: they give slightly under the finger and ease back.
- Tapping the grabber moves to the next detent, and from the largest back to
  the smallest, as on iOS. The default grabber colours are easier to see.
- The close, back and icon-action glyphs are larger inside the same circles, a
  disabled CTA's label is darker, and a dark sheet has a hairline edge so it
  stands out from a dark screen.
- A paged sheet changes height on the same curve as its pages slide on, so the
  two move as one.

**New**

- `BubblesSheetMetrics.maxWidth` centres a sheet at a fixed width on tablets
  and in landscape. It then stays a floating card at every detent. The default
  is unchanged: a sheet fills the width.
- `showBubblesPagedSheet(dark: true)`.
- `routeSettings` on `showBubblesSheet` and `showBubblesPagedSheet`, so a
  navigator observer can tell one sheet from another.
- `BubblesSheetHaptics.copyWith`.

**Performance**

- Dragging a sheet no longer repaints its body, only the surface behind it, and
  the grabber no longer rebuilds on every frame of a drag.

The example app is rebuilt around realistic sheets, in light and dark.

## 0.8.2

- A tall `fit` sheet holds still when its text wraps. The floating inset
  follows the sheet's height and sets the content's width, so a line that
  wrapped at one width and not at the other made the sheet jump between two
  sizes on every frame for as long as it was open. The inset now stops
  following the height once it finds such a loop, and a drag away from that
  height carries on from where it stopped; left to rest elsewhere, the sheet
  eases back to the inset that height calls for. The bottom corners follow the
  same value. Sheets whose text does not loop look as before.

## 0.8.1

- A sheet pulled past its top detent by its scrolling content, rather than by
  its header, springs back again. In 0.8.0 such a release could leave the sheet
  hanging tens of points above its detent and creeping home over several
  seconds, after a slow release as much as a flick, and worst on Android with
  content short enough not to scroll. smooth_sheets settles that case with the
  content's own scroll physics, restarted from rest on every frame, and each
  step went back through the new rubber band, which gives only a few pixels a
  frame on the way home. The release, and a fling that runs a list into its end
  and carries the sheet past its detent, now hand the sheet to the same spring
  a header drag settles with. The list stops its own animation at the same
  time, so it takes taps again as soon as the sheet is back. The rubber band
  while dragging, and the opening and closing springs, are unchanged.

## 0.8.0

- Opening and closing now follow the native iOS sheet frame by frame. A
  UIKit sheet on iOS 26.5 was screen-recorded and its top edge tracked in every
  frame: it opens on a critically damped spring that is 99% of the way in at
  about 360 ms, and closes on a slightly stiffer one, about 375 ms to 99%. The
  sheet used to slide in over a fixed-length curve and travel a whole screen
  height, so a short sheet spent its first frames off-screen and then arrived
  late. A sheet opened or closed by a button, a barrier tap or the back
  gesture now runs on those measured springs, travels only its own distance
  from the bottom edge, and the barrier fades in step with it. Measured the
  same way, the Bubbles sheet stays within about a point of the native curve
  on every frame.
- The default barrier behind `showBubblesSheet`, `BubblesSheetPage` and
  `showBubblesPagedSheet` now dims the screen to 20% black instead of about
  32%. The same recording shows UIKit dimming the presenting screen to roughly
  20% black, so the old default read noticeably heavier than the system sheet
  it sits beside. Apps that want the darker look can still pass
  `barrierColor: const Color(0x52000000)`.
- Dragging now carries the finger's speed. Pulling past the largest detent,
  or up on a sheet that cannot grow, meets a rubber band that resists more the
  further it is pulled instead of a hard stop. A flick is projected forward
  from its release velocity, so a quick throw lands on the detent it is
  heading for rather than the nearest one, and the settle starts at the speed
  the finger left with. A downward swipe that dismisses keeps that speed into
  the exit instead of restarting a fixed animation, and a swipe that does not
  dismiss springs back from the finger's velocity. A paged sheet settles the
  same way.

## 0.7.1

- On Android, a sheet now sits above the navigation bar. The sheet floated a
  fixed 16dp off the bottom edge, which suits the iOS home indicator but not
  Android: a 3-button navigation bar is 48dp, so a bottom-anchored CTA or
  footer ended up partly under the Back, Home and Recents buttons, and a
  gesture bar left it on the handle. While a sheet floats, `showBubblesSheet`
  and `showBubblesPagedSheet` now lift it clear of the bar. That lift gives way
  as the sheet is dragged into its edge-flush, so at the `large` detent the
  sheet still runs edge-to-edge to the bottom of the screen. There
  `showBubblesSheet` pads its content, CTA and footer by the part of the bar
  the sheet covers. A paged sheet's page sees that part as its bottom
  `MediaQuery` view padding, so a `SafeArea` keeps it clear. With the keyboard
  open the sheet sits on the keyboard alone, because Android's keyboard inset
  already includes the bar. iOS is unchanged: the sheet still floats over the
  home indicator.

## 0.7.0

- `BubblesSheetAction` takes an optional `icon`. A header that needs a toggle
  or a menu opener in the trailing slot could only show a text label, which
  reads poorly for a control like "show people" and makes the two corners of
  the header look unrelated. With an `icon`, the trailing slot draws a circular
  button the same size as the close button, so the two corners match; `label`
  stays required and becomes the screen-reader label, so the button is never
  unnamed. An action without an `icon` renders exactly as before.
- `BubblesSheetThemeData.actionIconBuilder` (with `BubblesSheetActionIcon` and
  `BubblesSheetActionIconWidgetBuilder`) lets an app draw that button with its
  own component, the same way `closeBuilder` does for the close button. The
  builder gets the same tight slot as the close button (`headerSlotWidth` by
  `headerRowHeight`), so a custom button is laid out the same way and the two
  corners cannot drift apart. The default, `buildDefaultActionIcon`, is drawn
  like `buildDefaultClose`. When the action is disabled its glyph takes the
  palette's `disabledAction` colour, the same token a disabled text action
  uses, rather than dimming the whole circle with a flat opacity, so disabled
  reads the same across both kinds of action. It also carries a tooltip with
  the `label`, so sighted users get a hover or long-press hint; the tooltip is
  excluded from semantics so a screen reader does not hear the label twice. The
  field is handled in `copyWith`, `lerp`, equality and `hashCode`.
- Only the modal sheet's header has a trailing slot; the paged-flow header
  reserves an empty slot there and is unchanged.
- A `BubblesSheetPage` updated in place with a new `title` and a new icon
  action shows both without remounting the body, because the route already
  reads the latest page on every build; a test now pins it.

## 0.6.0

- Added `BubblesSheetPage<T>`, a `Page` that shows the same sheet as
  `showBubblesSheet`, so a sheet can be a route in a `Navigator(pages: ...)` or
  a `go_router` `pageBuilder` and be reachable by URL. Apps that moved to
  declarative navigation had to either call `showBubblesSheet` imperatively
  from a listener, which the page stack knows nothing about, or rebuild the
  chrome by hand and lose the shared spring, swipe-dismiss and controller
  teardown. The page and `showBubblesSheet` now share one route builder,
  defaults and option checks, so chrome, spring, swipe-dismiss, transition and
  controller teardown stay the same.
- A page that matches the open one (same key, or both unkeyed) updates the sheet
  in place, because the route reads the latest page on every build; a
  declarative app that changes a title or CTA expects the sheet to follow.
  `detents`, `initialDetent` and `dismissKeyboardOnDrag` stay fixed for the
  route's life: changing the snap grid under a parked sheet would strand it off
  a detent, and toggling keyboard dismissal changes the widget tree and
  remounts the sheet. Give the page a new key to change them.
- `BubblesSheetPage` forwards `canPop` and `onPopInvoked`, so `canPop: false`
  blocks the swipe, the barrier and the close button alike.
- The page fires the present haptic only when its route is pushed: pages in
  the initial stack, restored pages and pages added underneath another route
  are not presentations, so they stay silent. The theme is read without making
  the navigator depend on `Theme`.
- `showBubblesSheet`'s signature and behaviour are unchanged.
- The package analyzes clean on Flutter 3.50. Flutter 3.47 deprecated
  `package:flutter/material.dart` in favour of `package:material_ui`, so every
  material import reported `deprecated_member_use` and `flutter analyze` failed,
  which also costs pub.dev analysis points. Moving to `material_ui` would need
  Flutter 3.47 and Dart 3.13, above this package's 3.44 / 3.11.1 floor, so that
  would be a breaking change for apps still on 3.44. Each import now carries a
  documented ignore for that one diagnostic instead; nothing else is
  suppressed, and the SDK constraints are unchanged.

## 0.5.0

- Added `showBubblesPagedSheet`, the paged counterpart to `showBubblesSheet`.
  Paged flows used to be assembled by hand from `ModalSheetRoute`, the paged
  viewport and surface, and a `SheetController` the caller had to dispose — and
  the obvious place to dispose it, the route future's `whenComplete`, is the
  same premature dispose that crashed modal sheets closed with the keyboard up.
  The new function owns the controller on its route and shares the modal
  sheets' spring, swipe-dismiss, transition, barrier and present haptic. The
  building blocks stay exported for custom compositions.
- Fixed the paged header's close button dismissing the wrong route when the
  sheet was pushed on a nested navigator. It popped the root navigator's top
  route; it now pops the navigator that hosts the sheet, and honours `PopScope`
  through `maybePop` the way the modal header already did.
- Fixed the primary CTA and the footer disappearing behind the software
  keyboard. The sheet already lifts itself above the keyboard, but the bottom
  bar was also told to hide by the keyboard's height, so it was pushed under it
  a second time — on an iPhone the whole 84pt CTA slot sat behind the keys and a
  tap on it closed the sheet through the barrier instead.
- Fixed paged sheets squaring off to the device edges when the keyboard lifts
  them. The modal sheet already discounted the keyboard when deciding how close
  it was to its large detent; the paged viewport and surface did not, so a
  focused field on a tall page could make the sheet lose its inset and its
  rounded bottom corners while it was still floating.
- Fixed "A SheetController was used after being disposed." when a sheet was
  closed with the keyboard up. The controller was disposed as soon as the route
  popped — the *start* of the exit animation — while the sheet was still on
  screen and still relaying out as the keyboard went down. The route now owns
  the controller and releases it only once the sheet has left the tree. The same
  early disposal made a sheet parked at the large detent round its flush bottom
  corners back off mid-exit; that is gone too.

  If you build a paged flow yourself, the same rule applies to your own
  `SheetController`: dispose it when the route is disposed, not in the route
  future's `whenComplete`.
- Fixed a disabled primary CTA being all but invisible on a `dark: true` sheet.
  Its greyed-out pill and label were tinted from the app's colour scheme, not
  from the sheet's palette, so a dark sheet in a light app drew a black-on-black
  button (about 1:1 contrast) — and a light sheet in a dark app had the same
  problem the other way round. The CTA and footer now read `onSurface` from the
  palette of the sheet they sit on; the enabled pill is unchanged.
- Sheets now snap to a detent with a critically damped spring instead of
  smooth_sheets' default, which is overdamped and creeps the last few points
  into place. Dropped from large back to fit on an iPhone simulator, the time
  from release to rest falls from about 680ms to about 370ms; drags that end
  with a flick were already carried home by the finger's velocity and are
  unchanged. The bounce at the ends of travel is the same.
- The drag handle is now usable with a screen reader. It used to announce
  "Drag to dismiss" on every sheet — including ones opened with
  `swipeDismissible: false`, which can't be dragged away — and offered no action,
  so VoiceOver and TalkBack users had no way to grow a sheet the way a sighted
  user drags its handle. It is now a "Sheet grabber" button whose increase and
  decrease actions step between the sheet's detents, with a dismiss action only
  when swipe-to-dismiss is actually enabled.
- **Look change:** a sheet resting at the medium detent — or at any height below
  its content — now floats like a sheet at the fit detent does: inset from the
  bottom edge, with bottom corners concentric with the display. It used to keep
  its side insets but run straight off the bottom of the screen, because the
  sheet is never laid out shorter than its content. Only the visible part is
  painted and hit-tested now, so nothing hidden under the inset is tappable;
  dragged below its lowest detent the sheet still slides away whole. The
  `02-detents.png` screenshot shows the old look.
- Fixed swipe-to-dismiss springing back when you let go while still moving.
  Dragged below its lowest detent, a sheet only dismissed if released dead still
  past a threshold, or flung faster than two screen-heights a second — a
  steady drag nearly off the bottom of an iPhone and released mid-motion
  snapped back up, because anything between "still" and "flung" fell through
  both rules. A deliberate downward release — from a fifth of a screen-height a
  second — now dismisses, while a slow peek still settles back and a still
  release keeps the distance rule. Flicks that merely carry the sheet to a
  lower detent are unaffected.
- Fixed floating sheets losing their bottom curve on displays with square
  corners (iPhone SE, most of web and desktop) and wherever the display radius
  can't be resolved. The floating bottom radius was the display's radius minus
  the inset, which is nothing on a square screen, so the sheet floated with
  rounded top corners over a square bottom. It now never drops below the top
  radius; curved displays are unchanged, and a flush sheet on a square screen is
  still square.
- The sheet surface repaints as the sheet moves instead of rebuilding its
  widgets on every frame of a drag.

## 0.4.0

- Added `BubblesSheetThemeData.closeBuilder`, the counterpart to `ctaBuilder`.
  The header's close control was the one piece of sheet chrome an app could not
  draw itself: it could be recoloured, resized and given a different glyph, but
  it was always the package's circle. An app with its own button component ended
  up with a single control in the sheet that no design system drew.

  The builder is handed a `BubblesSheetClose` carrying the glyph, the dismissal
  callback, *this* sheet's palette — a sheet picks its chrome from its own `dark`
  flag, so a builder cannot work that out from context — and `closeButtonSize`.
  Dismissal stays the package's, so a replaced control cannot forget to close.

  Both headers honour it. The default, `buildDefaultClose`, is the same circle
  as before, so this is additive: no existing sheet changes.

## 0.3.1

- Fixed the close button rendering at different sizes in the two headers. The
  modal sheet drew it at 44pt and the paged sheet at 36pt, which showed up as an
  obvious jump when opening one sheet after the other.

  `NavigationToolbar` — which the modal header uses so it can offer a trailing
  action — gives its leading slot a *tight* height, and a tight parent
  constraint beats `Container`'s own `width`/`height`. The circle is now
  centered inside the slot, so `closeButtonSize` decides its size in both
  headers. The tap target stays a full 44pt.
- Screenshots retaken, since they showed the oversized button.

## 0.3.0

- The flush bottom corners now resolve themselves on **iOS as well as Android**.
  The package depends on
  [`screen_corner_radius`](https://pub.dev/packages/screen_corner_radius) for the
  platforms `dart:ui` doesn't answer for, so there is nothing to wire up.
- **This makes bubbles_sheet a plugin package: Android and iOS only.** On web and
  desktop the radius resolves to `0` and the corners square off. If you need
  those platforms, pin `0.2.0` and pass `deviceCornerRadius` yourself.
- On iOS the radius comes from a private `UIScreen` property, since Apple
  publishes no API for it. Pass `deviceCornerRadius` explicitly if you would
  rather not ship that.
- The lookup is asynchronous. A sheet opened before it lands repaints once the
  radius arrives; `BubblesDeviceCornerRadius.ensureResolved()` lets you start it
  during app startup instead.

## 0.2.0

**Breaking:** requires Flutter 3.44, and `BubblesSheetMetrics.deviceCornerRadius`
is now `double?` rather than `double`.

- The flush bottom corners now resolve themselves on Android 12+, by reading
  `FlutterView.displayCornerRadii` (Flutter 3.44+) per-view at build time.
  `dart:ui` reports those radii in physical pixels; they are converted to
  logical pixels for you. Note that `dart:ui` populates them **only** on Android
  API 31+ — on iOS and elsewhere the value is `null`, and you should keep
  supplying `deviceCornerRadius` yourself.
- `deviceCornerRadius` becomes an override rather than the only source. Passing
  it still always wins, so existing code behaves exactly as before.
- The example now reads the real device radius instead of hardcoding one, which
  was giving it a visibly tighter curve than the bezel it was meant to match.
- Screenshots, in the README and in pub.dev's own gallery.

## 0.1.0

- Initial release, extracted from the Arch Wallet app.
- `showBubblesSheet` — modal sheet with `fit` / `medium` / `large` detents,
  iOS-style scroll-to-drag handoff, and corners that go flush with the device
  bezel at the largest detent.
- Header chrome: drag handle, leading close button, centered title, and a
  trailing text action.
- Sticky primary CTA (static, built, or driven by a `Listenable`) and sticky
  footer slots.
- `BubblesPagedSheet*` chrome for multi-page flows built on `PagedSheet`.
- `BubblesSheetThemeData` — a `ThemeExtension` carrying palettes, geometry,
  type, icons, haptic hooks, and the CTA builder.
