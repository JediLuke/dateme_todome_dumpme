# Changelog

## 0.2.0 — unreleased

Pass 2 (`PLAN_PASS2.md`). Entries are added as checkpoints land.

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
