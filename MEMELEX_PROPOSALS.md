# Proposals for memelex

TodoMe depends on memelex as a path dependency and does not modify it (the
already-applied exceptions are the `tidbits.status` column, memelex commit
`81c9a3e`, and #7 below). Anything else TodoMe would like from memelex is
recorded here with the change that would be made, and worked around on the
TodoMe side meanwhile.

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

**TodoMe status**: resolved — no change needed. `Memelex.My.TODOs.new/1`
already accepts `meta:` (and `status:`), so creation is a single write.
`meta["is_draft?"]` is added only when a TidBit is created with no `data`.

## 5. Transitive `hackney` has open advisories

`mix deps.get` reports `hackney 1.25.0 VULNERABLE!` — `EEF-CVE-2026-47071`
(HIGH), `EEF-CVE-2026-47075` (MEDIUM), `EEF-CVE-2026-47069` (LOW). It reaches
TodoMe only through memelex → `httpoison` → `hackney`. A memelex bump of
`httpoison`/`hackney` (or a move to `Req`/`Finch`) would clear it for every
embedder. TodoMe makes no HTTP calls itself.

## 6. `TidBit.modify/2` cannot *change* a due or planned date

`memelex/lib/structs/memex_concepts/tidbit.ex:520-548` (and the
`"planned_date"` clause above it) raises when the TODO already has one:

```elixir
[%{"due_date" => _dd} = _t_meta] ->
  raise "This TODO already has a planned date."
```

So `Memelex.My.TODOs.set_due_date/2` can set a date once and never move it —
which makes rescheduling, the most ordinary thing one does to a TODO,
impossible through the canonical API. (The message is also copied from the
planned-date clause.) The fix is to merge like every other meta modification:

```elixir
[t_meta] when is_map(t_meta) ->
  %{tidbit | meta: [Map.merge(t_meta, due_date)]}
```

**TodoMe workaround**: writes dates with
`Wiki.update(tidbit, %{merge_meta: %{"due_date" => date}})`, which is still a
canonical `TidBit.modify/2` path. See `DEVIATIONS.md` 2026-08-16.

## 7. `boot_agents?` — loading a memex should not mean running its agents
**APPLIED** in memelex on branch `agent-runtime-refactor` (uncommitted at the
time of writing), 2026-08-18.

Loading an environment compiled every `.ex` under `<memex>/agents` before the
wiki opened, and started a process for every active agent a second later.
Measured on the JediLuke memex (1986 TidBits, 31 agent files):

```
17:41:05.101  Compiling 31 files from /agents in parallel...
17:41:30.878  Compiled 31 files from /agents in 25777ms   ← 25.8s
17:41:30.882  Migrations already up
17:41:30.882  1986 TidBits loaded from wiki.db            ← 4ms later
17:41:31.907  [error] AgentHandler error during boot_agents: %FunctionClauseError{}
```

So a TODO client paid 26 seconds to compile agents that then failed to boot,
for data that took 4 milliseconds to reach. The window opened first, which is
why it read as "empty list, then suddenly TODOs" rather than as a slow start.

There were two agent compiles, and the only existing switch gated the cheap
one: `AgentHandler.boot_custom_agents?/0` was hardcoded `true` with a
`# TODO where do we actually get this??`, and covered only
`precompile_agent_modules/2` (active agents, skipped anything already loaded).
The blanket pass in `Environment.load_environment_into_memory/1` was ungated.

The change is one key gating both:

```elixir
# lib/memelex.ex
def boot_agents?, do: Application.get_env(:memelex, :boot_agents?, true)

# lib/environment/environment.ex — was unconditional
if Memelex.boot_agents?() do
  compile_and_load_files_in_sub_dir(memex_env, "/agents")
end

# lib/supervision_tree/memex_env/agent_handler.ex
def boot_custom_agents?(), do: Memelex.boot_agents?()
```

`/plugins` still compiles unconditionally — its comment is right that custom
structs must be loaded before TidBits can be decoded. `AgentHandler` still
starts, so `My.Agents.boot/1` still works on demand and compiles the one
agent's source itself. Nothing is removed; it just stops being eager.

**TodoMe side**: `TodoMe.Memex.Boot.start!/0` sets
`Application.put_env(:memelex, :boot_agents?, false)` next to the existing
`:started_by_flamelex?`.

**Measured after** (same memex, `mix run --no-start`):

```
=== memex ready in 356ms; 191 TODOs fetched in 249ms ===
```

25.8s → 0.36s.
