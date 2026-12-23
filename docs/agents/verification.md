# Verification — bubbles_sheet

`tool/harness/verify` is the only thing that decides whether this repo's changes pass. An
agent's judgement is not verification; the daemon-signed verify record is.

The checks below are this repository's actual commands (CI runs the same ones; there is no
Makefile here) — see `AGENTS.md` for where each one came from. All of
it is configured in `.claude/harness/config.json`; nothing else (in particular not the
legacy `.claude/docs/routing.yaml`) is read by the harness.

## Tiers

| Check | Command | fast | normal | full |
|---|---|:--:|:--:|:--:|
| `format` | `dart format --output=none --set-exit-if-changed .` | ✓ | ✓ | ✓ |
| `analyze` | `flutter analyze` (repo root — this also analyses `example/`) | ✓ | ✓ | ✓ |
| `test` | `flutter test` | | ✓ | ✓ |
| `example_analyze` | `flutter analyze` in `example/` | | ✓ | ✓ |
| `publish_dry_run` | `flutter pub publish --dry-run` | | | ✓ |

- **fast** — static only, a couple of seconds. The working loop.
- **normal** — adds the widget-test suite and the demo app. The default for any change
  under `lib/` or `test/`, and for `analysis_options.yaml`.
- **full** — adds the pub.dev release gate. Required for `pubspec.yaml`, `CHANGELOG.md`,
  `LICENSE`, `.pubignore`, `lib/bubbles_sheet.dart` (the public export barrel) and `doc/**`
  (the screenshots `pubspec.yaml` points at, which `publish --dry-run` validates).

Which tier a change *requires* comes from `risk.rules` in `.claude/harness/config.json`
(first match wins, `*` is the `fast` floor); the completion gate takes the highest of the
task's declared tier, that tier and the tier the verify run recorded. Declaring `fast` on
a change to `pubspec.yaml` does not make it a fast change.

## Affected-check selection

Each check declares the paths it reads (`verification.checks.<name>.inputs`). Within the
required tier a verify runs only the checks whose inputs the change touches; the others are
recorded `not_applicable` and still satisfy the tier.

| Check | Inputs | Why |
|---|---|---|
| `format` | `**/*.dart`, both `analysis_options.yaml`, both `pubspec.yaml` | formats every Dart file in the tree; reads the formatter settings and the language version |
| `analyze` | same as `format` | the root `flutter analyze` analyses `example/` too (checked: a lint planted in `example/lib/main.dart` fails it) |
| `test` | `lib/**`, `test/**`, `pubspec.yaml`, `dart_test.yaml` | the widget tests import only the package |
| `example_analyze` | `example/**`, `lib/**`, `pubspec.yaml`, `analysis_options.yaml` | the demo depends on the package by `path: ../` and includes the root lint set |
| `publish_dry_run` | `lib/**`, `test/**`, `example/**`, `doc/**`, `bin/**`, `assets/**`, `pubspec.yaml`, `README.md`, `CHANGELOG.md`, `LICENSE`, `analysis_options.yaml`, `.pubignore` | everything that ships in the archive and that pub validates |

What that means in practice:

- a `test/` change runs `format`, `analyze`, `test` — not `example_analyze`;
- an `example/` change runs `format`, `analyze` (and `example_analyze` at normal) — not `test`;
- a `doc/`, `CHANGELOG.md`, `LICENSE` or `.pubignore` change runs only `publish_dry_run`
  (declaring them as its inputs is what keeps them out of the inert class, so a deleted
  `LICENSE` or a bad `.pubignore` is still caught);
- `README.md`, `docs/**`, `AGENTS.md`, `CLAUDE.md`, `.claude/docs/**`, `.gitignore` and
  `.claude/harness-version` (the last two are `verification.inert_paths`: no check reads
  them) run nothing locally;
- `.claude/harness/**` and `tool/harness/**` are harness policy: touching them runs every
  check of the tier. So does any tracked path no check declares — the safe default for a
  new top-level file. When you add a file a check reads outside these globs, add it to
  that check's `inputs` in the same change; `harness repo doctor` (W6/W7) and
  `harness repo map` flag gaps.

`analyze` also declares `env_inputs: ["example/pubspec.lock"]`: the root run resolves the
demo's dependencies, which the built-in dependency markers (root and subdir only) do not see.

To see what a change would run without running it:

```
tool/harness/verify --dry-run --json --files test/snap_spring_test.dart
```

## Known state of this repo

Recorded here because a check that is green for the wrong reason is worse than a red one:

- **`format` is clean.** The bootstrap left 13 of 14 Dart files unformatted; the repo
  has since been formatted at the 120-column width it is written to.
- **`analyze` and `example_analyze` are clean under Flutter 3.50.** 3.47 deprecated
  `package:flutter/material.dart` in favour of `package:material_ui`, which needs Flutter
  ≥3.47 — above this package's `>=3.44.0` floor. So each of those imports carries a
  documented `// ignore: deprecated_member_use` (PR #16) instead of moving.
- **`test` is green**: 270 tests at the 0.9.0 release.
- **CI** (`.github/workflows/ci.yml`) runs every check on each PR, and the tests again on the
  3.44 floor with downgraded dependencies.

## Result semantics

`passed` only if every selected check in the tier actually ran and exited zero (or was
reused from a signed pass with the same inputs and environment). `failed` if any check
failed. `incomplete` if a required check could not run — the `flutter` CLI missing, a
timeout, no `*_test.dart` under `test/`. **`incomplete` is not `passed`.** A check
recorded `not_applicable` was not selected because the change touched none of its inputs.

## Scoping

```
tool/harness/verify                              # the tier completion requires
tool/harness/verify full                         # an explicit tier (never below the required one)
tool/harness/verify fast --files a.dart b.dart   # an explicit file set
tool/harness/verify fast --local                 # unsigned quick check
```

## Independent review

Review runs only through `tool/harness/review`, performed by the reviewer configured in the
active global harness policy (`~/.claude/harness/current/policies/global.md`); this repo
only sets the floors, in `review.rules` of `.claude/harness/config.json`. Review is
required for what consumers compile against — `pubspec.yaml`, `lib/bubbles_sheet.dart`,
`lib/src/bubbles_sheet_theme.dart`, `LICENSE` — and, at `fast`, for `AGENTS.md`. Any change
to `.claude/harness/**` or `tool/harness/**` gets an adversarial review regardless.
