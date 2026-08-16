# Proposals for memelex

TodoMe depends on memelex as a path dependency and does not modify it (the one
already-applied exception is the `tidbits.status` column, memelex commit
`81c9a3e`). Anything else TodoMe would like from memelex is recorded here with
the change that would be made, and worked around on the TodoMe side meanwhile.

---

## 1. Generalise `:started_by_flamelex?` to `:embedded?`

`memelex/lib/app.ex:19` reads `Application.get_env(:memelex, :started_by_flamelex?)`
to decide whether to start `Memelex.EventListener`. Every embedder now sets a
flag named after a different application: TodoMe sets `started_by_flamelex?:
true` in `TodoMe.Memex.Boot.start!/0` while not being flamelex.

```elixir
# lib/app.ex
embedded? =
  Application.get_env(:memelex, :embedded?) ||
    Application.get_env(:memelex, :started_by_flamelex?) ||   # deprecated alias
    false
```

Keep the old key working for a release so flamelex is not broken by the rename.

**TodoMe workaround**: sets `:started_by_flamelex?` and carries a comment
saying why.

## 2. Let embedders skip the Nx/LLM stack

`memelex/lib/app.ex:33` always starts `Memelex.LLModels.AsyncBooter`, which
starts `Memelex.LLModels.Supervisor`. For a TODO app this is pure cost: TodoMe
boots in ~5 CPU-seconds and ~1.3 GB RSS, most of it Nx/EXLA that it never uses,
and it logs an `XLA_TARGET` warning on every start.

```elixir
base_children =
  [ ... ] ++
    if Application.get_env(:memelex, :start_llm_servers?, true),
      do: [Memelex.LLModels.AsyncBooter],
      else: []
```

**TodoMe workaround**: none available; it pays the cost.

## 3. `My.TODOs.set_status/2` has an unreachable-by-design second clause

`memelex/lib/api/my_todos.ex:597-606` defines a guarded clause for
`@valid_statuses` and then an *identical unguarded* clause, so an invalid
status is written rather than rejected. Either delete the second clause (let
it raise `FunctionClauseError`) or make it return `{:error, :invalid_status}`.
The current shape means the guard documents an intent it does not enforce.

**TodoMe workaround**: `TodoMe.Memex.TODOs` guards on
`TodoMe.Core.Status.all()` before calling.

## 4. `TidBit.new/1` (`ConstructorLogic.construct/1`) and `meta:`

`TodoMe.Memex.TODOs.create/1` wants to create a TODO with `meta` (priority,
dates) in one write. If `Memelex.Utils.TidBits.ConstructorLogic.construct/1`
accepted a `meta:` key, creation would be one `Wiki.save` instead of
`new` + `save`, and would emit one `:tidbit_saved` event instead of two.

**TodoMe status**: verified in P0.4 — see `DEVIATIONS.md` for what was found
and which path TodoMe takes.

## 5. Transitive `hackney` has open advisories

`mix deps.get` reports `hackney 1.25.0 VULNERABLE!` — `EEF-CVE-2026-47071`
(HIGH), `EEF-CVE-2026-47075` (MEDIUM), `EEF-CVE-2026-47069` (LOW). It reaches
TodoMe only through memelex → `httpoison` → `hackney`. A memelex bump of
`httpoison`/`hackney` (or a move to `Req`/`Finch`) would clear it for every
embedder. TodoMe makes no HTTP calls itself.
