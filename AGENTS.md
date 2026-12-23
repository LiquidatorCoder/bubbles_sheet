# bubbles_sheet — agent working rules

Discovered from this repository on 2026-09-21. Everything here is observed, not assumed:
if a rule below is not backed by a file in this repo, it does not belong here.

## What this repo is

A **published Dart/Flutter widget package** (`bubbles_sheet`; the version is in
`pubspec.yaml`): pill-shouldered, iOS-26-style modal bottom sheets built on
`package:smooth_sheets`. Plus a demo app under `example/`.

- Library source: `lib/bubbles_sheet.dart` (the public export barrel) and `lib/src/`:
  `bubbles_sheet.dart` (`showBubblesSheet`, the detents, the chrome),
  `bubbles_paged_sheet.dart` (`showBubblesPagedSheet` and the paged-flow chrome),
  `bubbles_sheet_theme.dart` (`BubblesSheetThemeData` and friends),
  `bubbles_sheet_actions.dart` (`BubblesSheetCta`/`BubblesSheetAction`),
  `device_corner_radius.dart` (`BubblesDeviceCornerRadius`). The rest are internal and
  not exported: `sheet_route.dart` (the route that owns the `SheetController` and the
  swipe-dismiss rule), `sheet_physics.dart` (the rubber band, the snap spring and the
  momentum snap grid), `scroll_overdrag_settle.dart` (hands a sheet its scrolling content
  pulled past the top detent back to that snap spring, which smooth_sheets' scroll-driven
  settle never reaches), `sheet_viewport.dart` (the viewport and
  surface both sheets share), `sheet_surface.dart` (where the painted surface ends and how its
  corners round, resolved at paint time), `pressable.dart` (tap, focus and press feedback for
  every chrome button), `pinned_bottom_bar.dart` (keeps the CTA and footer at the visible
  bottom of a stretched sheet), `sheet_accessibility.dart` and `flush_offset.dart` (the keyboard-aware
  edge-flush threshold shared by both sheets).
- The barrel **also re-exports `package:smooth_sheets/smooth_sheets.dart` wholesale**, so
  consumers get `SheetController`, `ModalSheetRoute` and friends from one import. Dropping
  that re-export breaks downstream imports that have nothing to do with this package's own
  types.
- Dependencies: `smooth_sheets ^1.0.2`, `screen_corner_radius ^3.0.0`. The latter is a
  platform-channel plugin, but **this repo contains no `android/`, `ios/` or other native
  directory of its own** — nothing here is built for a device.
- Demo app: `example/` — its own pubspec (`publish_to: "none"`), depends on the package by
  `path: ../`, includes `../analysis_options.yaml`. No `android/`/`ios/` committed either:
  `example/integration_test/` holds an on-device e2e/perf suite whose iOS runner is
  generated locally (see its README), excluded from analysis, and never committed. Its
  pubspec carries a standing comment that it is **deliberately not a workspace member**,
  because it ships inside the published archive and `resolution: workspace` there breaks
  `pub get` for anyone who downloads it. Do not "tidy" that into a workspace.
- Lints: `analysis_options.yaml` includes
  `package:very_good_analysis/analysis_options.10.2.0.yaml` with a documented override
  block (`public_member_api_docs: false`, `lines_longer_than_80_chars: false`,
  `cascade_invocations: false`, and others — each has a comment saying why).
- SDK constraints (`pubspec.yaml`): Dart `^3.11.1`, Flutter `>=3.44.0`. The Flutter floor
  is not arbitrary — `pubspec.yaml` records that 3.44 is where
  `FlutterView.displayCornerRadii` lands, which is what resolves the flush-corner radius
  on Android 12+ without the host supplying one. Lowering it silently breaks that path.
- `pubspec.yaml` also declares four `screenshots:` entries pointing into `doc/screenshots/`.
  Those PNGs are tracked and are validated by `flutter pub publish --dry-run`.

**The package is published to pub.dev.** `lib/`'s public surface, `pubspec.yaml`'s
version/metadata, `doc/screenshots/` and `LICENSE` are therefore a release path, not
ordinary source — see `.claude/docs/routing.yaml`.

## Commands (the real ones)

There is **no Makefile and no script runner** in this repo. `.github/workflows/ci.yml` runs
the same commands on every PR, on the current stable Flutter and on the 3.44 floor with the
oldest dependencies `pubspec.yaml` allows. These are the actual toolchain commands:

| Purpose | Command |
|---|---|
| Static analysis | `flutter analyze` |
| Format check | `dart format --output=none --set-exit-if-changed .` |
| Format (write) | `dart format .` |
| Tests | `flutter test` |
| Demo app analysis | `flutter analyze` from `example/` |
| Release dry-run | `flutter pub publish --dry-run` |
| Dependencies | `flutter pub get` |

Run them through `tool/harness/verify <tier>` rather than one at a time — that is what the
completion gate reads.

## Test layout

`test/` holds flutter_test widget tests. They are named by the behaviour they pin, not one-per-source-file:

| File | Pins |
|---|---|
| `bubbles_sheet_test.dart` | the chrome, the CTA/close builders, pop values, the dark palette |
| `bubbles_sheet_theme_test.dart` | `BubblesSheetThemeData` resolution, `copyWith`, `lerp` |
| `close_button_test.dart` | one close-button size across both headers |
| `cta_contrast_test.dart` | a disabled CTA tinted from the sheet's own palette |
| `device_corner_radius_test.dart` | the two radius sources and the async repaint |
| `drag_handle_semantics_test.dart` | the grabber's screen-reader label and actions |
| `fit_detent_test.dart` | `fit` snapping back to the natural content height |
| `floating_bottom_radius_test.dart` | floating bottom corners never tighter than the top |
| `gesture_physics_test.dart` | the rubber band at the edges, momentum snapping, velocity-seeded settle and swipe-dismiss exit, and no bounce unless a finger threw the sheet |
| `keyboard_lift_test.dart` | content, CTA and footer staying above the keyboard |
| `native_transition_test.dart` | button/barrier/back open and close following UIKit's measured springs frame by frame, from the sheet's own distance to the screen bottom, with the barrier linear in the sheet's position |
| `paged_sheet_test.dart` | paged-flow teardown |
| `partial_detent_float_test.dart` | partial detents floating inset, with rounded corners |
| `sheet_teardown_test.dart` | the `SheetController` outliving the sheet subtree |
| `show_paged_sheet_test.dart` | `showBubblesPagedSheet`'s lifecycle and header close |
| `scroll_overdrag_test.dart` | a sheet pulled past its top detent by its scrolling content (slow release, flick, a list flung into its end) back at the detent within 1 s, with the content still taking taps |
| `snap_spring_test.dart` | snapping to a detent quickly, with at most a slight overshoot |
| `swipe_dismiss_test.dart` | when a downward release below the lowest detent dismisses |
| `chrome_overflow_test.dart` | long CTA titles, trailing actions and large text staying inside the chrome |
| `drag_repaint_test.dart` | a drag not repainting the body |
| `grabber_tap_test.dart` | a tap on the grabber stepping detents, its screen-reader target, and no rebuild per drag frame |
| `keyboard_parked_corners_test.dart` | rounded corners at large while the keyboard is up |
| `keyboard_press_test.dart` | chrome buttons from a hardware keyboard, and press feedback |
| `max_width_test.dart` | a capped sheet staying a centred floating card |
| `paged_back_test.dart` | system back stepping back a page; barrier, swipe and close closing the sheet |
| `reduce_motion_test.dart` | a fade instead of a slide under Reduce Motion |
| `sheet_context_test.dart` | caller themes, `dark` paged sheets, route settings |
| `pinned_bottom_bar_test.dart` | the CTA and footer painted, tapped and read at the bottom of a stretched sheet |
| `sheet_semantics_test.dart` | route scope, title, barrier and button labels |

There are **no golden tests** — nothing calls `matchesGoldenFile`, so there is no golden
directory to update and no platform pinning to worry about. New tests follow the same
by-behaviour naming.

`BubblesDeviceCornerRadius` holds **static mutable state** (a `ValueNotifier` plus an
in-flight future) and is reset with `tearDown(BubblesDeviceCornerRadius.resetForTesting)`.
Any new test that touches a sheet's corner radius must do the same, or it leaks into the
next test.

## Architecture conventions

Observable, and deliberately short — this is a widget package, not a layered app:

- `lib/bubbles_sheet.dart` exports the public API. Anything not exported there is
  internal; adding or removing an export is a public-API change.
- `lib/src/` holds the implementation. Private types there are `_`-prefixed
  (`_BubblesSheetSurface`, `_FitDetent`, `_FlushOffset`) and are genuinely private.
- `BubblesSheetThemeData` is a `ThemeExtension`: every colour, measurement, icon, haptic
  and chrome builder lives on it, and sheets pick it up with no wiring at the call site.
  New chrome knobs belong there, not as new `showBubblesSheet` parameters.
- A `ThemeExtension` has to stay internally consistent: a field added to
  `BubblesSheetThemeData` (or to `BubblesSheetPalette`/`BubblesSheetMetrics`/
  `BubblesSheetHaptics`) must be handled in `copyWith` **and** `lerp` in the same change.
- `example/` must never be imported by `lib/`. The dependency runs one way only.

No state-management, DI, routing or persistence conventions exist in this repo — do not
introduce one as a side effect of another change.

## Rules for agents

- Never edit `example/` to make a `lib/` change look like it works; fix `lib/`.
- A change to `lib/bubbles_sheet.dart`'s exports, to any exported widget's or
  `showBubblesSheet`'s signature, to `BubblesSheetThemeData`'s public fields, or to
  `pubspec.yaml`'s `version` is a **release-path** change: full tier, and `CHANGELOG.md`
  gets an entry in the same change. This repo's CHANGELOG entries are prose explaining
  *why*, not one-line bullets — match that.
- Do not lower the `flutter:` constraint in `pubspec.yaml` without reading the comment
  above it first.
- `pubspec.lock` (root and `example/`) is gitignored here and is not part of any change set.
- `doc/screenshots/*.png` are release assets referenced from `pubspec.yaml`; do not
  regenerate or rename them unless asked.

## Known baseline (2026-12-23, at the 0.9.0 release)

`dart format --output=none --set-exit-if-changed .` and `flutter analyze` are clean and
`flutter test` is 270/270 green, on Flutter 3.50.1 and on 3.44.3 with downgraded
dependencies. See `docs/agents/verification.md` for the check tiers.
