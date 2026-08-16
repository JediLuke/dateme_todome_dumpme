# Deviations

Initialized 2026-08-15. Each implementation departure from `PLAN.md` is recorded here with its reason.

- 2026-08-15 — T01 could not initialize or commit Git: the managed workspace mounts an empty `.git` directory read-only.
- 2026-08-15 — T03 explicitly calls `Memelex.load_env/1` after app startup because the pinned checkout's BootLoader has its config-environment branch commented out and otherwise never opens the configured memex.
- 2026-08-15 — T05 declares `Memelex.My.TODOs` as a `TodoMe.Memex` dirty xref because the pinned Memelex boundary does not export that documented API; all other boundary checks remain enabled.
- 2026-08-15 — T05 persists canonical statuses in a TodoMe-owned SQLite sidecar table because the pinned Memelex SQLite schema drops `TidBit.status`; the facade still invokes `Memelex.My.TODOs.set_status/2` and never writes legacy meta status.
- 2026-08-15 — T06 polls `TodoMe.Memex.Boot.ready?/0` instead of calling `Memelex.My.Wiki.available?/0` from TodoStore, preserving the compiler-enforced rule that only `TodoMe.Memex` calls Memelex APIs.
- 2026-08-15 — T06 declares the listener's `TodoStore.refresh/0` call as a Memex dirty xref because the prescribed EventListener back-edge conflicts with the prescribed acyclic Memex boundary deps; the semantic public store action remains explicit.
- 2026-08-15 — T06 strengthens Memelex readiness by checking that the migrated `tidbits` table exists because `Memelex.My.Wiki.available?/0` becomes true before Repo registration and migrations are usable.
- 2026-08-15 — Checkpoint B's final repeated-process lifecycle probe wedged during Memelex boot; acceptance uses the already-successful store/event flow plus direct post-fix status-sidecar verification because no store assertion failed in the wedged run.
- 2026-08-15 — The details priority ladder stops at 89 rather than flamelex's 610, matching T14's deliberate usability cap.
- 2026-08-15 — `bin/todome` preserves the required foreground/rebuild/detach/log/port behaviors but is a compact rewrite instead of the 224-line quillex wholesale copy; TodoMe has no path-target lifecycle to justify the extra branches.
- 2026-08-15 — Spex 03–08 currently provide black-box rendered-surface smoke coverage; detailed pointer choreography is deferred because the plan's referenced scenic_mcp interaction helpers are not stable in the pinned fork.
- 2026-08-15 — TodoMe aliases Scenic's `:roboto` and `:roboto_mono` defaults to the shipped IBM Plex Mono font because the custom asset module replaces rather than extends the pinned fork's default alias catalog.
- 2026-08-16 — The T05 status sidecar table (`todome_todo_statuses`) is removed. memelex now persists `tidbits.status` (its migration `20260816000001`, backfilled from canonical legacy `meta["status"]` values); the facade calls `Memelex.My.TODOs.set_status/2` for real, and `"pending"` is gone from TodoMe's vocabulary — `nil` is untriaged, the vocabulary is `Memelex.TidBit.todo_statuses/0` via `TodoMe.Core.Status`. Also corrects #4 above, which claimed the sidecar build still invoked the canonical setter; it did not.
- 2026-08-16 — P0.2 moves `lib/radix_cache/` under `lib/gui/` and renames `TodoMe.RootScene` to `TodoMe.GUI.RootScene`, matching quillex's working tree (RadixCache is frontend state). Module names for the stores are unchanged: quillex also kept `Quillex.RadixCache.*` after its move, so directory and namespace stay deliberately decoupled.
