# Changelog

## 0.2.0 — unreleased

Pass 2 (`PLAN_PASS2.md`). Entries are added as checkpoints land.

### Checkpoints B, C and D — 2026-08-16

- Rewrote the rendering contract: a full rebuild happens only when the layer
  set changes, and everything else messages surviving components. The create
  dialog takes a whole typed title (it took one character), the details editor
  works at all, and a cold boot logs no component crashes.
- Cards became pure drawing functions — ~200 fewer processes on the board —
  with clicks routed by primitive id, which is also how one-click completion
  and the checkbox arrived.
- Added keyboard navigation, driven by a single command table that also
  renders the help overlay, so a binding cannot exist undocumented.
- Added a tools bar and a status bar as components; `last_error` and the key
  hints are visible for the first time.
- Search now searches the whole collection rather than the current filter's
  subset.
- The release bundles memelex, so `bin/todome` runs a release that boots; the
  launcher gained quillex's foreground/rebuild/staleness behaviour.
- Twelve spex that drive the UI replaced seven that asserted labels were
  visible; writing them found six real defects, listed in `DEVIATIONS.md`.

### Checkpoint A — 2026-08-16 (hygiene)

- Pinned the toolchain (`.tool-versions`, erlang 28.1 / elixir 1.20.2-otp-28)
  and aligned `scenic_widget_contrib` with quillex's revision.
- Moved `lib/radix_cache/` under `lib/gui/` and renamed `TodoMe.RootScene` to
  `TodoMe.GUI.RootScene`, so the store line is a compile error again; shrank
  the public boundary from 16 exports to 6 and added architecture tests.
- Added `Core.Cursor`, `Core.History` and `Core.Status`, and closed the unit
  test gaps listed in `DEEP_DIVE.md`.
- Rewrote `TodoMe.Memex.TODOs` onto Memelex's canonical setters, made reads
  non-raising, and made creation a single write.
- Replaced the placeholder palette with quillex-derived theme tokens.

77 tests green; the app launches against a real memex (191 TODOs) and applies
the new `tidbits.status` migration on first open.

## 0.1.0 — 2026-08-15

- Added standalone and headless TodoMe runtimes over Memelex.
- Added pure filtering, sorting, Kanban, date, validation, and color logic.
- Added retained TodoStore/ViewStore snapshots and external EventBus refresh.
- Added list, details/editor, creation dialog, completion/deletion, and Kanban Scenic UI.
- Added public embedding API, release launcher, ExUnit tests, Scenic spex, and architecture documentation.
