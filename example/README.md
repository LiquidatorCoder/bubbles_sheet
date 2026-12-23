# bubbles_sheet example

A gallery of sheets. Run it from this directory (add the platform folders first
with `flutter create --platforms=ios,android .`, they are not committed):

```sh
flutter run
```

| Section | Demos |
| --- | --- |
| Basics | sort picker, fit to content, delete confirmation, locked sheet |
| Content & scrolling | three-detent token list, content taller than the screen, full-height list, live resizing |
| Forms & state | a header action and button that follow the body, a profile form, autofocus |
| Flows | a three-page checkout with `showBubblesPagedSheet` |
| Chrome | dark sheet, no chrome, a branded sheet from a local theme |

The app follows the system's light or dark setting; the button in the top corner
switches it. `lib/main.dart` holds the app and the smallest example; each demo is
in `lib/src/demos/`.
