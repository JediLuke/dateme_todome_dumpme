defmodule TodoMe.RadixCache.TodoStore do
  @moduledoc """
  Owns the TODO collection, the query over it, and the keyboard cursor, as one
  retained snapshot.

  Collection and query live together on purpose. If they were separate stores,
  a filter change and the rows it selects would arrive as two publications and
  a frame could show one query's control with another query's rows. Publishing
  `all`, `visible`, `board`, the query and the cursor together makes that
  impossible: every published snapshot is internally consistent.

  `board` is derived here rather than in the Kanban pane so that the pane and
  the cursor agree about what column a TODO is in — two independent groupings
  would eventually disagree, and the disagreement would look like a cursor
  bug.

  The cursor is a uuid (`TodoMe.Core.Cursor` explains why not an index) and is
  re-resolved after every recompute, so it survives filtering, searching and
  external writes.
  """

  use GenServer
  require Logger

  alias TodoMe.Core
  alias TodoMe.Memex
  alias TodoMe.RadixCache.Sources

  @initial %{
    all: [],
    # Whether a memex is open: false once `memex_changed/0` finds none (a
    # hosted TodoMe after Merlinex's Close Memex), true again when one opens.
    # An empty `all` can't tell "no TODOs" from "no memex" (Merlinex M-398).
    # Standalone TodoMe always has one open, so it starts true.
    memex?: true,
    visible: [],
    # The list as a tree (QA B-165): `Core.Tree.rows/4` of the query's
    # matches, with the uuids of the parents the user has opened. Collapsed
    # to start. `visible` is the TidBits of the drawn rows, top to bottom,
    # less the "↻" leaves; `match_count` is how many TODOs the query matched,
    # drawn or behind a caret, which is what the status bar counts.
    rows: [],
    expanded: MapSet.new(),
    # The parents whose caret was pressed open during the current search
    # (Q-036): they draw every subtask, not just the matches. Emptied when
    # the search is.
    search_open: MapSet.new(),
    match_count: 0,
    board: [],
    # `Core.Blockers.waiting_counts/1` of `all`: a TODO's open blockers, by
    # uuid, for the board's Blocked column and the "waiting on N" badge (QA
    # B-275). Computed once per change, not per drawn card.
    waiting: %{},
    filter: {:top_priority, 25},
    sort: :default,
    search: "",
    cursor: nil,
    revision: 0,
    last_error: nil,
    # When `last_error` last changed (monotonic ms), so the status bar can
    # let a newer `ViewStore` line show over an older error (QA B-294).
    last_error_at: nil,
    # The uuid of the TODO the last `create_todo/1` wrote, so the frontend
    # can say where it went once it has landed: the filter or a search may
    # hide it (QA B-023).
    last_created: nil,
    # `{ref, :ok | :error}` for the last `update_todo/3`: the editor stays
    # open until its own Save lands, so a refused one keeps the draft. The
    # ref makes every answer a new snapshot, which `publish/2` never drops
    # (QA B-436).
    last_write: nil,
    # The uuids that descriptions link to but that name no live tidbit,
    # deleted TODOs above all: `all` leaves those out, so the pane could
    # not tell them from other memex notes (QA B-261).
    gone_links: MapSet.new(),
    # Today in the chosen zone, and the zone itself — so a pane, a card or a
    # spex asks the snapshot what day it is rather than the UTC clock.
    today: nil,
    time_zone: :system,
    # `{uuid, above, below}` after a write re-sorted the open TODO `uuid`
    # within the list: the rows on either side of its old place, so `j`/`k`
    # step on from there (list spec §4, T-161; `Core.Cursor.moved_step/4`).
    # nil once the cursor moves, or once the list says the row stayed in
    # view (`moved_in_view/1`, T-168).
    moved_from: nil
  }

  @filters [
    :all,
    :active,
    :high_priority,
    :this_week,
    :this_month,
    :next_30_days,
    :overdue,
    :needs_triage,
    :cancelled,
    :done
  ]
  @sorts [
    :default,
    :priority_high,
    :priority_low,
    :due_soonest,
    :date_newest,
    :date_oldest,
    :title_asc,
    :title_desc
  ]
  @statuses Core.Status.all()
  # How long an error must have been on the status line before opening
  # another TODO clears it (QA B-283).
  @error_read_ms 1_000

  @doc "The empty snapshot, for components hydrating before the store publishes."
  def initial, do: %{@initial | today: Core.Clock.today(), time_zone: Core.Clock.time_zone()}

  @doc "Today, in the chosen zone."
  def today, do: Core.Clock.today()

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  @doc "The retained snapshot (eventually consistent; use `sync/0` in tests)."
  def get_state, do: Scenic.PubSub.get(Sources.todos())

  @doc "A synchronous read that also flushes queued casts."
  def sync, do: GenServer.call(__MODULE__, :sync)

  def refresh, do: GenServer.cast(__MODULE__, :refresh)

  @doc """
  The memex was loaded or closed (memelex's `:wiki_loaded`, `:memex_closed`).
  The store looks at what is open now: another memex than the one read
  before means a switch in the host (Merlinex's Open or New Memex), so the old
  memex's TODOs, cursor, open TODO and errors go before the new one is read,
  and none is shown or written in the wrong memex; no memex open empties the
  store; the same memex again (an import) is a plain reload (Merlinex M-131).
  """
  def memex_changed, do: GenServer.cast(__MODULE__, :memex_changed)

  # ── settings ──────────────────────────────────────────────────────────────

  @doc """
  Chooses the zone "today" is reckoned in: `:system` or a `Core.Clock.zones/0`
  name. The choice is applied and saved as the default at once, so it
  survives a restart (shell spec §2, T-96). A save that fails leaves the zone
  applied and says why in `last_error`.
  """
  def set_time_zone(zone) do
    if Core.Clock.valid?(zone),
      do: GenServer.cast(__MODULE__, {:set_time_zone, zone}),
      else: raise(ArgumentError, "unknown time zone #{inspect(zone)}")
  end

  # ── query ─────────────────────────────────────────────────────────────────

  def set_filter(filter) when filter in @filters,
    do: GenServer.cast(__MODULE__, {:set_filter, filter})

  def set_filter({tag, count} = filter)
      when tag in [:top_priority, :newest, :oldest, :random] and is_integer(count) and count > 0,
      do: GenServer.cast(__MODULE__, {:set_filter, filter})

  def set_sort(sort) when sort in @sorts, do: GenServer.cast(__MODULE__, {:set_sort, sort})

  def set_search(query) when is_binary(query),
    do: GenServer.cast(__MODULE__, {:set_search, query})

  # ── cursor ────────────────────────────────────────────────────────────────

  def set_cursor(uuid) when is_binary(uuid) or is_nil(uuid),
    do: GenServer.cast(__MODULE__, {:set_cursor, uuid})

  @doc """
  Names the TODO the details pane shows (`nil` once it closes).

  While a TODO is open, it and the cursor are one "current" TODO, so a
  search, filter or write that hides it leaves the cursor on it, with no row
  highlighted, instead of moving it to a row the pane doesn't show (QA
  Q-027). Kept inside the store and never published: the view already
  publishes what is open.
  """
  def pin(uuid) when is_binary(uuid) or is_nil(uuid), do: GenServer.cast(__MODULE__, {:pin, uuid})

  @doc """
  Names the view the cursor walks (the view store's `mode`).

  The board draws every TODO, so on it a card the list's search or filter
  hides keeps the cursor through a write or a refresh; resolved against the
  list, `>` on such a card threw the highlight onto a list row and the next
  key acted on a card nobody chose (QA B-238). Kept inside the store and
  never published, as `pin/1` is.
  """
  def cursor_view(mode) when is_atom(mode), do: GenServer.cast(__MODULE__, {:cursor_view, mode})

  @doc """
  Puts the cursor on `uuid`, first making the list show it: the search is
  cleared if it hides the TODO, and the filter goes to "All" if that still
  does. Opening a TODO the list doesn't show strands the user on it (QA
  B-067, B-055's dead end). An unknown uuid changes nothing.
  """
  def reveal(uuid) when is_binary(uuid), do: GenServer.cast(__MODULE__, {:reveal, uuid})

  @doc """
  Moves the keyboard cursor.

  The mode comes from the caller because only the frontend knows which view is
  showing, and having this store read `ViewStore` would put a second store's
  state in this one's snapshot — a coupling that outlives the convenience.
  """
  def move_cursor(direction, mode) when mode in [:list, :kanban],
    do: GenServer.cast(__MODULE__, {:move_cursor, direction, mode})

  @doc """
  Says the re-sort that last moved the open TODO `uuid` left its row wholly
  in view, so `j`/`k` step from where it is drawn and its old place
  (`moved_from`) is forgotten (list spec §4 "j/k after it", T-168). Only the
  list knows its scroll, so only it can tell; a record for another TODO, or
  none, is left as it is.
  """
  def moved_in_view(uuid) when is_binary(uuid),
    do: GenServer.cast(__MODULE__, {:moved_in_view, uuid})

  @doc "Opens a parent's row in the list to show its subtasks, or shuts it again."
  def toggle_expanded(uuid) when is_binary(uuid),
    do: GenServer.cast(__MODULE__, {:toggle_expanded, uuid})

  @doc """
  Opens (`true`) or shuts (`false`) a parent's row. Unlike `toggle_expanded/1`
  it says which, so a second key press that outran the snapshot can't flip
  the row back (QA B-165 piece 4: → and ←).
  """
  def set_expanded(uuid, open?) when is_binary(uuid) and is_boolean(open?),
    do: GenServer.cast(__MODULE__, {:set_expanded, uuid, open?})

  @doc "Moves the cursor's TODO one column left or right on the board."
  def move_cursor_status(steps) when steps in [-1, 1],
    do: GenServer.cast(__MODULE__, {:move_cursor_status, steps})

  # ── writes ────────────────────────────────────────────────────────────────

  def create_todo(form) when is_map(form), do: GenServer.cast(__MODULE__, {:create_todo, form})

  def set_status(uuid, status)
      when is_binary(uuid) and (is_nil(status) or status in @statuses),
      do: GenServer.cast(__MODULE__, {:set_status, uuid, status})

  @doc "Creates a new TODO as a child of `parent_uuid`."
  def add_subtask(parent_uuid, title) when is_binary(parent_uuid) and is_binary(title),
    do: GenServer.cast(__MODULE__, {:add_subtask, parent_uuid, title})

  def set_priority(uuid, priority)
      when is_binary(uuid) and (is_nil(priority) or (is_integer(priority) and priority >= 1)),
      do: GenServer.cast(__MODULE__, {:set_priority, uuid, priority})

  @doc """
  Metadata saves immediately.

  Changing a status, a priority or a date is a complete user action rather
  than a draft — merlinex's spec is explicit that metadata has no Save button
  — so each is its own action instead of part of the editor's form.
  """
  def set_due_date(uuid, date) when is_binary(uuid) and (is_nil(date) or is_struct(date, Date)),
    do: GenServer.cast(__MODULE__, {:set_due_date, uuid, date})

  def set_planned_date(uuid, date)
      when is_binary(uuid) and (is_nil(date) or is_struct(date, Date)),
      do: GenServer.cast(__MODULE__, {:set_planned_date, uuid, date})

  @doc "Marks a TODO done, or back to untriaged if it already is."
  def toggle_complete(uuid) when is_binary(uuid),
    do: GenServer.cast(__MODULE__, {:toggle_complete, uuid})

  def mark_complete(uuid) when is_binary(uuid), do: set_status(uuid, "done")

  def update_todo(uuid, attrs) when is_binary(uuid) and is_map(attrs),
    do: GenServer.cast(__MODULE__, {:update_todo, uuid, attrs})

  @doc """
  The TODO as stored now, read from the memex in the caller's process. The
  snapshot misses a write another program made (no event reaches this
  store), so an editor checks its Save against this (Merlinex M-333).
  """
  @spec stored(binary()) :: {:ok, %Memelex.TidBit{}} | {:error, String.t()}
  def stored(uuid) when is_binary(uuid), do: Memex.TODOs.get(uuid)

  @doc "As `update_todo/2`, answering in the snapshot's `last_write`."
  def update_todo(uuid, attrs, ref) when is_binary(uuid) and is_map(attrs) and is_reference(ref),
    do: GenServer.cast(__MODULE__, {:update_todo, uuid, attrs, ref})

  def delete_todo(uuid) when is_binary(uuid), do: GenServer.cast(__MODULE__, {:delete_todo, uuid})

  @doc """
  A parent's subtree (QA B-076 piece 3, the user's "ask each time").

  `complete_all/1` completes the TODO and every open TODO below it;
  `delete_all/1` soft-deletes the whole subtree; `delete_keeping_children/1`
  ("Just this one") first moves the direct children up to the TODO's own
  parent, or to top level, then deletes only the TODO. Writes go child
  first, one TODO at a time, each with its own history line, and stop at the
  first failure, so a failure midway leaves the TODO itself as it was.
  """
  def complete_all(uuid) when is_binary(uuid),
    do: GenServer.cast(__MODULE__, {:complete_all, uuid})

  def delete_all(uuid) when is_binary(uuid), do: GenServer.cast(__MODULE__, {:delete_all, uuid})

  def delete_keeping_children(uuid) when is_binary(uuid),
    do: GenServer.cast(__MODULE__, {:delete_keeping_children, uuid})

  @doc """
  Makes a TODO a subtask of `parent_uuid`, or top-level when it is nil (QA
  B-076 piece 4). The old parent is logged in the TODO's history; a parent
  that would make a loop is refused with `last_error` and nothing written.
  """
  def set_parent(uuid, parent_uuid)
      when is_binary(uuid) and (is_nil(parent_uuid) or is_binary(parent_uuid)),
      do: GenServer.cast(__MODULE__, {:set_parent, uuid, parent_uuid})

  @doc """
  Makes a TODO wait on `blocker_uuid` (QA INBOX U-011, B-275 piece 2). Every
  other link is kept; the TODO itself, a TODO that isn't live, or a link that
  would close a loop is refused with `last_error` and nothing written.
  """
  def add_blocker(uuid, blocker_uuid) when is_binary(uuid) and is_binary(blocker_uuid),
    do: GenServer.cast(__MODULE__, {:add_blocker, uuid, blocker_uuid})

  @doc """
  Drops the status line's error: the user has thrown away what it was about,
  as Esc or Cancel does a refused edit (QA B-293).
  """
  def dismiss_error, do: GenServer.cast(__MODULE__, :dismiss_error)

  @doc "Stops a TODO waiting on `blocker_uuid`, keeping every other link."
  def remove_blocker(uuid, blocker_uuid) when is_binary(uuid) and is_binary(blocker_uuid),
    do: GenServer.cast(__MODULE__, {:remove_blocker, uuid, blocker_uuid})

  # ── server ────────────────────────────────────────────────────────────────

  @impl GenServer
  def init(:ok) do
    # The saved defaults set the zone before the first snapshot is reckoned.
    case TodoMe.RadixCache.SettingsFile.load() do
      %{time_zone: zone} -> Core.Clock.put_time_zone(zone)
      _none -> :ok
    end

    snap = initial()
    Scenic.PubSub.register(Sources.todos())
    Scenic.PubSub.publish(Sources.todos(), snap)
    send(self(), :initial_refresh)
    schedule_day_check()

    {:ok,
     %{
       snap: snap,
       boot_tries: 0,
       seed: new_seed(),
       pinned: nil,
       board?: false,
       error_at: nil,
       written_out: nil,
       # The directory of the memex `all` was read from, once a
       # `memex_changed/0` has found one open and ready (M-131).
       memex: nil
     }}
  end

  @impl GenServer
  def handle_call(:sync, _from, state), do: {:reply, state.snap, state}

  @impl GenServer
  def handle_info(:initial_refresh, state) do
    cond do
      Memex.Boot.ready?() ->
        # Once per boot, before the first read: older subtasks get the
        # `subtask_of` link TodoMe now reads (QA B-076; it only adds).
        migrate_subtask_links()
        {:noreply, do_refresh(state)}

      state.boot_tries >= 120 ->
        Logger.error("TodoStore: memelex never became available; staying empty")
        {:noreply, state}

      true ->
        Process.send_after(self(), :initial_refresh, 250)
        {:noreply, %{state | boot_tries: state.boot_tries + 1}}
    end
  end

  # Nothing else tells the store that midnight has passed: an app left open
  # overnight kept yesterday's Overdue, date filters and `today` until the
  # next edit (QA B-052). A poll rather than a timer set for midnight, because
  # a suspended machine and a zone change both move the day under a timer.
  def handle_info(:day_check, state) do
    schedule_day_check()

    if Core.Clock.today() == state.snap.today,
      do: {:noreply, state},
      else: {:noreply, recompute(state, state.snap)}
  end

  # Every memex save casts a refresh, and each is a full reload: a burst of
  # 1000 writes (a bulk seed, another client, the boot's migration) queued
  # 1000 of them and froze the store for minutes (QA B-132). One reload reads
  # whatever all the waiting ones would have, so they go with it.
  @impl GenServer
  def handle_cast(:refresh, state) do
    drop_queued_refreshes()
    {:noreply, do_refresh(state)}
  end

  def handle_cast(:memex_changed, state) do
    drop_queued_refreshes()
    # A memex named but not yet readable (a load under way) counts as none:
    # its `:wiki_loaded` comes next and switches to it.
    open = if Memex.Boot.ready?(), do: Memex.Boot.open_directory()
    {:noreply, follow_memex(state, open)}
  end

  def handle_cast({:set_filter, filter}, state) do
    state = reseed(state, filter != state.snap.filter)
    {:noreply, recompute(state, %{state.snap | filter: filter})}
  end

  # A new sort starts at the top: with no TODO open, the highlight goes to the
  # new first row. Kept, it was chased to wherever the sort took it, often the
  # list's last screen (QA B-180, Q-039). An open TODO keeps it, so the pane
  # and the highlight still agree; the board keeps its card (B-238).
  def handle_cast({:set_sort, sort}, state) do
    snap = %{state.snap | sort: sort}
    restart? = sort != state.snap.sort and is_nil(state.pinned) and not state.board?
    snap = if restart?, do: %{snap | cursor: nil}, else: snap
    {:noreply, recompute(state, snap)}
  end

  # A zone changes how times are drawn and nothing else: the cursor stays
  # where it was, none included. Unlike a new sort (B-180) a pick from no
  # cursor must not light the first row, or the next space acts on a TODO
  # nobody chose (QA F-041).
  def handle_cast({:set_time_zone, zone}, state) do
    Core.Clock.put_time_zone(zone)

    snap =
      case TodoMe.RadixCache.SettingsFile.update(%{time_zone: zone}) do
        {:ok, _path} -> %{state.snap | time_zone: zone}
        {:error, reason} -> %{state.snap | time_zone: zone, last_error: save_failed(reason)}
      end

    {:noreply, recompute(state, snap, hold_cursor: true)}
  end

  def handle_cast({:set_search, search}, state) do
    # The bar is one line, but a paste can carry a newline into it (QA B-112).
    search = Core.Validate.one_line(search)
    # Whitespace changes no query, so it keeps a `random:` sample (QA B-272).
    state = reseed(state, String.split(search) != String.split(state.snap.search))
    {:noreply, recompute(state, %{state.snap | search: search})}
  end

  # A refusal ("Would make a loop: …") speaks about the TODO it was made on:
  # once another opens, or the pane shuts, the user has moved on and the
  # status bar's hints come back (QA B-283). Not in the gesture that set it,
  # though: a delete that fails and shuts the pane would hide its own failure
  # (D17), so an error younger than `@error_read_ms` stays. A write that
  # fails again says so again, and a failed read comes back with the next
  # refresh.
  def handle_cast(:dismiss_error, state),
    do: {:noreply, publish(state, %{state.snap | last_error: nil})}

  def handle_cast({:pin, uuid}, %{pinned: uuid} = state), do: {:noreply, state}

  def handle_cast({:pin, uuid}, %{snap: %{last_error: error}} = state) when is_binary(error) do
    state = %{state | pinned: uuid}

    if System.monotonic_time(:millisecond) - (state.error_at || 0) >= @error_read_ms,
      do: {:noreply, publish(state, %{state.snap | last_error: nil})},
      else: {:noreply, state}
  end

  def handle_cast({:pin, uuid}, state), do: {:noreply, %{state | pinned: uuid}}
  # Leaving the board, a cursor on a card the list hides comes back to a list
  # row: left there, no row was highlighted and Enter opened a TODO the list
  # didn't show (QA B-238). The open TODO's pin still wins (Q-027).
  # Coming onto the board during a search, a cursor on a TODO the search
  # hides from it moves to a card it draws (Merlinex M-397).
  def handle_cast({:cursor_view, mode}, state) do
    left_board? = state.board? and mode != :kanban
    searching_board? = not state.board? and mode == :kanban and state.snap.search != ""
    state = %{state | board?: mode == :kanban}
    {:noreply, if(left_board? or searching_board?, do: recompute(state, state.snap), else: state)}
  end

  def handle_cast({:set_cursor, uuid}, state),
    do:
      {:noreply,
       publish(%{state | written_out: nil}, %{state.snap | cursor: uuid, moved_from: nil})}

  def handle_cast({:reveal, uuid}, %{snap: snap} = state) do
    shows? = fn query_snap -> Enum.any?(query(query_snap, state.seed), &(&1.uuid == uuid)) end
    # A subtask behind a collapsed caret is shown by opening its parents.
    above = MapSet.new(Core.Subtasks.ancestors(snap.all, uuid))
    snap = %{snap | expanded: MapSet.union(snap.expanded, above)}

    cond do
      not Enum.any?(snap.all, &(&1.uuid == uuid)) ->
        {:noreply, state}

      shows?.(snap) ->
        {:noreply, recompute(state, %{snap | cursor: uuid})}

      shows?.(%{snap | search: ""}) ->
        state = reseed(state, true)
        {:noreply, recompute(state, %{snap | search: "", cursor: uuid})}

      true ->
        state = reseed(state, true)
        {:noreply, recompute(state, %{snap | search: "", filter: :all, cursor: uuid})}
    end
  end

  def handle_cast({:move_cursor, direction, :list}, state) do
    cursor =
      Core.Cursor.moved_step(
        state.snap.cursor,
        state.snap.visible,
        direction,
        state.snap.moved_from
      ) ||
        Core.Cursor.move(
          state.snap.cursor,
          state.snap.visible,
          direction,
          hidden_under(state.snap) || written_under(state)
        )

    {:noreply,
     publish(%{state | written_out: nil}, %{state.snap | cursor: cursor, moved_from: nil})}
  end

  def handle_cast({:move_cursor, direction, :kanban}, state) do
    cursor = Core.Cursor.move_board(state.snap.cursor, state.snap.board, direction)
    {:noreply, publish(state, %{state.snap | cursor: cursor})}
  end

  def handle_cast({:moved_in_view, uuid}, %{written_out: {uuid, {:moved, _}}} = state),
    do: {:noreply, publish(%{state | written_out: nil}, %{state.snap | moved_from: nil})}

  def handle_cast({:moved_in_view, _uuid}, state), do: {:noreply, state}

  def handle_cast({:toggle_expanded, uuid}, %{snap: snap} = state) do
    {set, _key} = expanded_set(snap)
    {:noreply, expand(state, uuid, not MapSet.member?(set, uuid))}
  end

  def handle_cast({:set_expanded, uuid, open?}, state),
    do: {:noreply, expand(state, uuid, open?)}

  def handle_cast({:move_cursor_status, steps}, state) do
    case Core.Cursor.adjacent_column(state.snap.cursor, state.snap.board, steps) do
      nil ->
        {:noreply, state}

      column ->
        uuid = state.snap.cursor
        {:noreply, write(state, fn -> Memex.TODOs.set_status(uuid, status_of(column)) end)}
    end
  end

  def handle_cast({:create_todo, form}, state) do
    case Core.Validate.new_todo_form(form) do
      :ok ->
        {:noreply,
         write(state, fn -> Memex.TODOs.create(form) end, fn created, snap ->
           # A new subtask opens its parent in the list (QA Q-025 piece a).
           open_above(created, %{snap | last_created: created.uuid})
         end)}

      {:error, message} ->
        # Validation lives here as well as in the dialog: a store must not
        # depend on its callers having been careful (pass 1's memelex notes
        # call the alternative "validation nihilism").
        {:noreply, publish(state, %{state.snap | last_error: message})}
    end
  end

  def handle_cast({:add_subtask, parent_uuid, title}, state) do
    case Core.Validate.new_todo_form(%{title: title}) do
      :ok ->
        {:noreply,
         write(
           state,
           fn -> Memex.TODOs.create(%{title: title, parent_uuid: parent_uuid}) end,
           &open_above/2
         )}

      {:error, _message} ->
        {:noreply, state}
    end
  end

  def handle_cast({:set_status, uuid, status}, state),
    do: {:noreply, write(state, fn -> Memex.TODOs.set_status(uuid, status) end)}

  def handle_cast({:toggle_complete, uuid}, state) do
    status = if current_status(state, uuid) == "done", do: nil, else: "done"
    {:noreply, write(state, fn -> Memex.TODOs.set_status(uuid, status) end)}
  end

  def handle_cast({:set_priority, uuid, priority}, state),
    do: {:noreply, write(state, fn -> Memex.TODOs.set_priority(uuid, priority) end)}

  def handle_cast({:set_due_date, uuid, date}, state),
    do: {:noreply, write(state, fn -> Memex.TODOs.set_due_date(uuid, date) end)}

  def handle_cast({:set_planned_date, uuid, date}, state),
    do: {:noreply, write(state, fn -> Memex.TODOs.set_planned_date(uuid, date) end)}

  def handle_cast({:update_todo, uuid, attrs}, state),
    do: {:noreply, write(state, fn -> Memex.TODOs.update_details(uuid, attrs) end)}

  def handle_cast({:update_todo, uuid, attrs, ref}, state) do
    {:noreply,
     write(
       state,
       fn -> Memex.TODOs.update_details(uuid, attrs) end,
       fn _tidbit, snap -> %{snap | last_write: {ref, :ok}} end,
       &%{&1 | last_write: {ref, :error}}
     )}
  end

  def handle_cast({:delete_todo, uuid}, state),
    do: {:noreply, write(unpin(state, [uuid]), fn -> Memex.TODOs.delete(uuid) end)}

  def handle_cast({:complete_all, uuid}, state) do
    open = still_live(Enum.map(Core.Subtasks.open_descendants(state.snap.all, uuid), & &1.uuid))

    {:noreply,
     write(state, fn -> each_write(open ++ [uuid], &Memex.TODOs.set_status(&1, "done")) end)}
  end

  def handle_cast({:delete_all, uuid}, state) do
    below = still_live(Enum.map(Core.Subtasks.descendants(state.snap.all, uuid), & &1.uuid))
    state = unpin(state, below ++ [uuid])
    {:noreply, write(state, fn -> each_write(below ++ [uuid], &Memex.TODOs.delete/1) end)}
  end

  def handle_cast({:delete_keeping_children, uuid}, state) do
    all = state.snap.all

    # A parent another client deleted is out of `all`: its link alone moved
    # the children under a deleted TODO, drawn top-level but linked and
    # logged as under it (QA B-380). They go to the top level instead.
    up =
      with %{} = todo <- Enum.find(all, &(&1.uuid == uuid)),
           up when is_binary(up) <- Core.Subtasks.parent_uuid(todo),
           true <- Enum.any?(all, &(&1.uuid == up)) do
        up
      else
        _none_or_gone -> nil
      end

    children = still_live(Enum.map(Core.Subtasks.children(all, uuid), & &1.uuid))

    {:noreply,
     write(unpin(state, [uuid]), fn ->
       with {:ok, _moved} <- each_write(children, &Memex.TODOs.set_parent(&1, up)),
            do: Memex.TODOs.delete(uuid)
     end)}
  end

  # A TODO moved under a collapsed parent stays drawn: the parent opens in
  # the same publish as the move, which alone read as the TODO dropped by the
  # filters (QA Q-025 piece c).
  def handle_cast({:set_parent, uuid, parent_uuid}, state) do
    opened = fn _moved, snap -> open_under(parent_uuid, snap) end
    {:noreply, write(state, fn -> Memex.TODOs.set_parent(uuid, parent_uuid) end, opened)}
  end

  def handle_cast({:add_blocker, uuid, blocker_uuid}, state),
    do: {:noreply, write(state, fn -> Memex.TODOs.add_blocker(uuid, blocker_uuid) end)}

  def handle_cast({:remove_blocker, uuid, blocker_uuid}, state),
    do: {:noreply, write(state, fn -> Memex.TODOs.remove_blocker(uuid, blocker_uuid) end)}

  # ── internals ─────────────────────────────────────────────────────────────

  # A delete from this app closes the pane over the TODO it deletes, but the
  # pane's `pin(nil)` arrives after the write: drop the pin first, so the
  # cursor falls to the next row as before rather than staying on the gone
  # TODO, which is for another client's delete (QA B-422).
  defp unpin(%{pinned: pinned} = state, uuids) do
    if pinned in uuids, do: %{state | pinned: nil}, else: state
  end

  # The descendants a subtree gesture writes, less those another program
  # deleted: a soft delete fires no event, so the list still holds them, and
  # each write refuses one (M-341). The gesture stopped there, half done,
  # its own TODO never completed or deleted, and the status line named the
  # subtask (Merlinex M-354, F-273). A deleted one is already gone: skip it.
  # The TODO the gesture is on is not filtered: its own write still refuses.
  defp still_live(uuids) do
    gone = Memex.TODOs.gone(uuids)
    Enum.reject(uuids, &MapSet.member?(gone, &1))
  end

  # Writes in order and stops at the first failure. An empty list is a no-op.
  defp each_write(uuids, fun) do
    Enum.reduce_while(uuids, {:ok, nil}, fn uuid, _acc ->
      case fun.(uuid) do
        {:ok, _tidbit} = ok -> {:cont, ok}
        {:error, _message} = error -> {:halt, error}
      end
    end)
  end

  # A new subtask's row is drawn: its parent and every row above that open.
  defp open_above(created, snap), do: open_under(Core.Subtasks.parent_uuid(created), snap)

  defp open_under(nil, snap), do: snap

  defp open_under(parent, snap) do
    above = [parent | Core.Subtasks.ancestors(snap.all, parent)]
    %{snap | expanded: MapSet.union(snap.expanded, MapSet.new(above))}
  end

  defp status_of(:untriaged), do: nil
  defp status_of(column) when is_atom(column), do: Atom.to_string(column)

  defp current_status(state, uuid) do
    case Enum.find(state.snap.all, &(&1.uuid == uuid)) do
      nil -> nil
      todo -> todo.status
    end
  end

  # The outcome goes into the *new* snapshot. Putting it into `state.snap`
  # first made `publish/2` compare it against itself, so a refused write that
  # changed no data (a blank title) was never published (QA B-031).
  # `on_ok` folds what a successful write returned into that snapshot, and
  # `on_error` marks a refused one.
  defp write(state, fun, on_ok \\ fn _tidbit, snap -> snap end, on_error \\ & &1) do
    case fun.() do
      {:ok, tidbit} ->
        do_refresh(state, on_ok.(tidbit, %{state.snap | last_error: nil}))

      {:error, message} ->
        Logger.warning("TodoStore write failed: #{message}")

        # A refusal is news even in the last one's words: published with a
        # fresh `last_error_at`, it replaces the line its gesture put up
        # while the busy memex made it wait. Kept as the same error, it was
        # never published and that "Deleted …" stood its full 4 s (QA B-437).
        refused = %{state | snap: %{state.snap | last_error: nil}}
        do_refresh(refused, on_error.(%{state.snap | last_error: message}))
    end
  end

  defp do_refresh(state), do: do_refresh(state, state.snap)

  defp follow_memex(state, nil), do: %{forget_memex(state, false) | memex: nil}
  defp follow_memex(%{memex: directory} = state, directory), do: do_refresh(state)

  # A switch: the subtask link migration runs on the new memex as boot runs
  # it on the first (it only adds), then the forgotten store reads it.
  defp follow_memex(state, directory) do
    migrate_subtask_links()
    do_refresh(%{forget_memex(state, true) | memex: directory})
  end

  defp migrate_subtask_links do
    with {:error, message} <- Memex.TODOs.migrate_subtask_links(),
         do: Logger.error("TodoStore: subtask link migration failed: #{message}")
  end

  # Everything the snapshot holds from one memex goes; the user's filter and
  # sort stay, and the revision keeps counting so the publish is never dropped.
  defp forget_memex(state, memex?) do
    kept = Map.take(state.snap, [:filter, :sort, :revision])
    snap = %{Map.merge(initial(), kept) | memex?: memex?}
    recompute(%{state | pinned: nil, written_out: nil, error_at: nil}, snap)
  end

  # A read can fail the same way a write can — a malformed TidBit in a real
  # memex makes some Memelex filters raise. Surface it and keep the previous
  # snapshot rather than crash-looping the store.
  defp do_refresh(state, snap) do
    read_from = Memex.Boot.open_directory()

    case Memex.TODOs.fetch_all() do
      {:ok, all} ->
        prune_edit_drafts(read_from, all)
        # `last_error` is deliberately left alone: it belongs to whoever set
        # it, and a refresh is not an acknowledgement.
        recompute(state, %{snap | all: Core.Sort.canonical(all), gone_links: gone_links(all)})

      {:error, message} ->
        Logger.error("TodoStore refresh failed: #{message}")
        recompute(state, %{snap | last_error: message})
    end
  end

  # Every TODO of the open memex was just read: kept Edit drafts of TODOs
  # that are gone from it go (Merlinex M-675, F-560). Only when the same
  # memex was open before and after the read: a read that raced a switch
  # in the host must not prune one memex's drafts by another's TODOs.
  defp prune_edit_drafts(nil, _all), do: :ok

  defp prune_edit_drafts(directory, all) do
    if Memex.Boot.open_directory() == directory,
      do: TodoMe.RadixCache.EditDraftStore.prune(directory, Enum.map(all, & &1.uuid))
  end

  # Only links to uuids outside `all` are looked up, usually none or a few,
  # so a refresh at 300 TODOs costs a scan of the descriptions.
  defp gone_links(all) do
    held = MapSet.new(all, & &1.uuid)

    all
    |> Enum.flat_map(&Core.Links.uuids(&1.data))
    |> Enum.reject(&MapSet.member?(held, &1))
    |> Memex.TODOs.gone()
  end

  defp drop_queued_refreshes do
    receive do
      {:"$gen_cast", :refresh} -> drop_queued_refreshes()
    after
      0 -> :ok
    end
  end

  defp schedule_day_check do
    interval = Application.get_env(:todo_me, :day_check_ms, 60_000)
    Process.send_after(self(), :day_check, interval)
  end

  # `hold_cursor: true` keeps a cursor that is none or still drawn as it is,
  # where `cursor/4` would seat a nil one on the first row.
  defp recompute(state, snap, opts \\ []) do
    snap = %{snap | today: Core.Clock.today()}
    matches = query(snap, state.seed)
    waiting = Core.Blockers.waiting_counts(snap.all)
    board = Core.Kanban.columns(board_todos(snap, matches), snap.sort, waiting)
    snap = if snap.search != "", do: snap, else: %{snap | search_open: MapSet.new()}
    rows = tree_rows(snap, matches)
    visible = drawn(rows, snap.all)

    held? =
      Keyword.get(opts, :hold_cursor, false) and
        (is_nil(snap.cursor) or Enum.any?(visible, &(&1.uuid == snap.cursor))) and
        not board_hides?(state, board, snap.cursor)

    cursor = if held?, do: snap.cursor, else: cursor(state, snap, visible, matches, board)
    state = %{state | written_out: written_out(state, snap, visible, cursor)}

    publish(state, %{
      snap
      | visible: visible,
        rows: rows,
        match_count: length(matches),
        board: board,
        waiting: waiting,
        cursor: cursor,
        moved_from: moved_from(state.written_out)
    })
  end

  # The board follows the search bar the way the list does (Merlinex M-397,
  # TodoMe T-143, Q-108 A = a): a query draws only its matches, so each
  # column's count is true. Without a query the board still draws every
  # TODO: following the Filter box too (whose default, Top priority, holds
  # no closed TODO) is T-143's other half.
  defp board_todos(%{search: ""} = snap, _matches), do: snap.all
  defp board_todos(_snap, matches), do: matches

  # The board draws only the search's matches, so a cursor on a TODO the
  # search hides would let space, x or > act on a card nobody can see
  # (Merlinex M-397 review; B-238's class).
  defp board_cards(board), do: Enum.flat_map(board, fn {_key, _title, todos} -> todos end)

  defp board_hides?(%{board?: true}, board, uuid) when is_binary(uuid),
    do: not Enum.any?(board_cards(board), &(&1.uuid == uuid))

  defp board_hides?(_state, _board, _uuid), do: false

  # While searching, a match's parents open down to it, and a caret pressed
  # open in this search shows all its subtasks (Q-036).
  defp tree_rows(snap, matches) do
    searching? = snap.search != ""
    opened = if searching?, do: snap.search_open, else: snap.expanded
    Core.Tree.rows(snap.all, matches, opened, open_matches: searching?, sort: snap.sort)
  end

  # While searching, a press shows or drops the subtasks the search left out,
  # and the parent keeps that state once the search is cleared.
  defp expanded_set(%{search: ""} = snap), do: {snap.expanded, :expanded}
  defp expanded_set(snap), do: {snap.search_open, :search_open}

  defp expand(%{snap: snap} = state, uuid, open?) do
    if Enum.any?(snap.all, &(&1.uuid == uuid)) do
      {set, key} = expanded_set(snap)
      snap = %{snap | expanded: toggle(snap.expanded, uuid, open?)}
      snap = Map.put(snap, key, toggle(set, uuid, open?))

      # A cursor the shut hides goes to the parent, as in any file tree; left
      # to `Core.Cursor.resolve/3` it fell to the next row after the hidden
      # ones, a TODO nobody aimed at (QA B-186). The open TODO's pin wins.
      # During a search a shut parent still draws its matches, so only a
      # cursor whose row goes moves (QA B-281).
      hidden? =
        not open? and snap.cursor != state.pinned and
          Enum.any?(Core.Subtasks.descendants(snap.all, uuid), &(&1.uuid == snap.cursor)) and
          not Enum.any?(
            drawn(tree_rows(snap, query(snap, state.seed)), snap.all),
            &(&1.uuid == snap.cursor)
          )

      snap = if hidden?, do: %{snap | cursor: uuid}, else: snap

      recompute(state, snap)
    else
      state
    end
  end

  defp toggle(set, uuid, true), do: MapSet.put(set, uuid)
  defp toggle(set, uuid, false), do: MapSet.delete(set, uuid)

  # A "↻" leaf repeats a TODO already drawn above it, so the cursor and `j`/`k`
  # step over it: it is drawn, and pressed, but it is not a row of its own.
  defp drawn(rows, all) do
    by_uuid = Map.new(all, &{&1.uuid, &1})
    for %{loop?: false, uuid: uuid} <- rows, do: Map.fetch!(by_uuid, uuid)
  end

  # A cursor on the open TODO stays there, shown or not (QA Q-027), and even
  # once another client has deleted it: the pane then says it is gone, and a
  # highlight on the row that slid into its place let space complete a TODO
  # the pane never showed (QA B-422). The store's own deletes unpin first.
  # On the board a cursor stays on its card while the board draws it (QA
  # B-238); one the search hides moves to the board's first card, or to none
  # when nothing matches (Merlinex M-397). Otherwise resolve against the list the cursor
  # was last valid in, so completing the TODO under the cursor leaves it on
  # whatever takes that row rather than throwing it back to the top.
  defp cursor(state, snap, visible, matches, board) do
    open? = is_binary(state.pinned) and snap.cursor == state.pinned

    cond do
      open? ->
        state.pinned

      state.board? and is_binary(snap.cursor) and not board_hides?(state, board, snap.cursor) ->
        snap.cursor

      state.board? and snap.search != "" ->
        case board_cards(board) do
          [first | _] -> first.uuid
          [] -> nil
        end

      demoted?(state.snap, snap, matches) ->
        Core.Cursor.resolve(snap.cursor, landing(visible, matches), state.snap.visible)

      written_off?(state.snap, snap, visible, matches) ->
        Core.Cursor.resolve(snap.cursor, landing(visible, matches), visible)

      Enum.any?(visible, &(&1.uuid == snap.cursor)) ->
        snap.cursor

      true ->
        shut_away(snap, visible, matches) || written_landing(state, snap, visible) ||
          Core.Cursor.resolve(snap.cursor, landing(visible, matches), state.snap.visible)
    end
  end

  # A new search or filter that leaves the highlighted TODO drawn only as a
  # match's dimmed parent moves the highlight onto a match, as if it had
  # vanished; one a click put on a context row during the same query stays
  # (QA B-286).
  defp demoted?(old, snap, matches) do
    query_changed? =
      {String.split(snap.search), snap.filter} != {String.split(old.search), old.filter}

    query_changed? and is_binary(snap.cursor) and matches != [] and
      not Enum.any?(matches, &(&1.uuid == snap.cursor))
  end

  # A write under the same query that leaves the highlighted match drawn only
  # as context, such as completing a parent "is:open" now keeps for its open
  # subtask, moves the highlight to the next match below it as drawn now: left
  # there, the next space reopened the parent (QA B-291).
  defp written_off?(old, snap, visible, matches) do
    is_binary(snap.cursor) and matches != [] and
      Enum.any?(old.rows, &(&1.uuid == snap.cursor and not &1.context?)) and
      Enum.any?(visible, &(&1.uuid == snap.cursor)) and
      not Enum.any?(matches, &(&1.uuid == snap.cursor))
  end

  # A vanished cursor lands on a match, never on a parent drawn only as the
  # context of one: the next row that survived a search was often that
  # dimmed parent, so Enter, Enter opened a TODO the search didn't match
  # (QA B-249). A cursor still drawn, even on a context row a click put it
  # on, stays, above.
  defp landing(visible, matches) do
    ids = MapSet.new(matches, & &1.uuid)

    case Enum.filter(visible, &MapSet.member?(ids, &1.uuid)) do
      [] -> visible
      hits -> hits
    end
  end

  # A cursor on a match that a shut caret now hides (clearing a search shuts
  # the parents it opened) goes up to its nearest drawn ancestor, as a caret
  # shut does (B-186). `resolve/3` took the next row the search had drawn
  # after it: a TODO nobody aimed at, 140 rows away in a long list (QA B-205).
  defp shut_away(%{cursor: uuid} = snap, visible, matches) when is_binary(uuid) do
    if Enum.any?(matches, &(&1.uuid == uuid)) and not Enum.any?(visible, &(&1.uuid == uuid)) do
      drawn = MapSet.new(visible, & &1.uuid)
      Enum.find(Core.Subtasks.ancestors(snap.all, uuid), &MapSet.member?(drawn, &1))
    end
  end

  defp shut_away(_snap, _visible, _matches), do: nil

  # An open TODO a caret shut hides (Q-027) steps from under its parent (B-264).
  defp hidden_under(snap), do: Core.Cursor.hidden_under(snap.cursor, snap.rows, snap.all)

  # A cursor a write took out of the list under the same query (Complete
  # under "Active" on the open TODO, which Q-027 keeps current) remembers the
  # row it was drawn under, so `j`/`k` step on from its place: from
  # `Cursor.move/3` it went to row 1, and a long list scrolled to the top
  # (QA B-355). A query that hides it keeps B-123's step onto the first row.
  defp written_out(state, snap, visible, cursor) do
    old = state.snap
    query = {String.split(snap.search), snap.filter}

    same? =
      cursor == old.cursor and query == {String.split(old.search), old.filter} and
        Enum.any?(old.visible, &(&1.uuid == cursor))

    cond do
      Enum.any?(visible, &(&1.uuid == cursor)) ->
        moved_out(state, snap, visible, cursor, same?)

      same? ->
        index = Core.Cursor.index_of(old.visible, cursor)
        {cursor, if(index > 0, do: Enum.at(old.visible, index - 1).uuid)}

      match?({^cursor, under} when not is_tuple(under), state.written_out) ->
        state.written_out

      true ->
        nil
    end
  end

  # A write that re-sorts the open TODO within the list (a pane Priority pick
  # under Priority sort) remembers the rows on either side of its old place,
  # so `j`/`k` go on from there as if it had not moved (list spec §4, T-161):
  # stepping from its new place scrolled the list after it, the chase T-160
  # stopped, one key later. "Moved" is both neighbours changing under the same
  # query and sort; a row added or taken next to it changes only one. The
  # record lasts until the cursor next moves; a write that leaves the cursor
  # where it was keeps it.
  defp moved_out(state, snap, visible, cursor, same?) do
    old = state.snap

    if same? and snap.sort == old.sort do
      was = neighbours(old.visible, cursor)
      now = neighbours(visible, cursor)

      cond do
        was != now and not shares_neighbour?(was, now) -> {cursor, {:moved, was}}
        was == now and match?({^cursor, {:moved, _}}, state.written_out) -> state.written_out
        true -> nil
      end
    end
  end

  defp neighbours(rows, uuid) do
    index = Core.Cursor.index_of(rows, uuid)
    at = fn i -> if i >= 0, do: rows |> Enum.at(i) |> then(&(&1 && &1.uuid)) end
    {at.(index - 1), at.(index + 1)}
  end

  defp shares_neighbour?({above, _}, {above, _}) when is_binary(above), do: true
  defp shares_neighbour?({_, below}, {_, below}) when is_binary(below), do: true
  defp shares_neighbour?(_old, _new), do: false

  defp moved_from({cursor, {:moved, {above, below}}}), do: {cursor, above, below}
  defp moved_from(_written_out), do: nil

  defp written_under(%{written_out: {cursor, under}, snap: snap}) when is_binary(under) do
    if cursor == snap.cursor and Enum.any?(snap.visible, &(&1.uuid == under)), do: under
  end

  defp written_under(_state), do: nil

  # Once the pane closes, the next write under the same query (a checkbox on
  # another row, or deleting the hidden TODO) lands that cursor on the row that
  # took its place; `resolve/3` had no place for it and went to row 1 (B-355).
  defp written_landing(%{written_out: {cursor, under}, snap: old}, snap, visible)
       when cursor == snap.cursor and is_binary(under) do
    same_query? =
      {String.split(snap.search), snap.filter} == {String.split(old.search), old.filter}

    if same_query? and Enum.any?(visible, &(&1.uuid == under)),
      do: Core.Cursor.move(cursor, visible, :down, under)
  end

  defp written_landing(_state, _snap, _visible), do: nil

  # Search runs over everything, not over the filtered subset: with the default
  # top-25 filter, searching the filtered list can only ever find what is
  # already on screen (`DEEP_DIVE.md` D10). A search is its own view of the
  # collection, and the filter resumes when it is cleared.
  defp query(%{search: ""} = snap, seed) do
    snap.all |> Core.Query.apply(seeded(snap.filter, seed)) |> Core.Sort.apply(snap.sort)
  end

  defp query(snap, seed) do
    # The bar speaks `Core.QueryLang` — facets, free text, limits. The whole
    # collection is passed twice: once as the set to filter, once as the
    # context relationship facets (`has:subtasks`) need.
    snap.all
    |> Core.QueryLang.run(snap.search, snap.all, seed: seed)
    |> Core.Sort.apply(snap.sort)
  end

  # A random sample is drawn from a seed the store keeps, and a new seed is
  # taken only when the query itself changes: otherwise every write redrew
  # it, and ticking off one TODO of a "Random 20" swapped the rest (QA B-064).
  defp seeded({:random, count}, seed), do: {:random, count, seed}
  defp seeded(filter, _seed), do: filter

  defp reseed(state, true), do: %{state | seed: new_seed()}
  defp reseed(state, false), do: state

  defp new_seed, do: :rand.uniform(4_294_967_296)

  # When the line's error first appeared, for the pin's B-283 rule.
  defp error_at(state, %{last_error: same}, %{last_error: same}), do: state.error_at
  defp error_at(_state, _old, _new), do: System.monotonic_time(:millisecond)

  defp publish(%{snap: old} = state, new_snap) do
    if Map.drop(new_snap, [:revision, :last_error_at]) ==
         Map.drop(old, [:revision, :last_error_at]) do
      state
    else
      error_at = error_at(state, old, new_snap)
      new_snap = %{new_snap | revision: old.revision + 1, last_error_at: error_at}
      Scenic.PubSub.publish(Sources.todos(), new_snap)
      %{state | snap: new_snap, error_at: error_at}
    end
  end

  defp save_failed(reason),
    do:
      "Could not save settings to #{TodoMe.RadixCache.SettingsFile.path()}: " <>
        format_reason(reason)

  defp format_reason(reason) when is_atom(reason),
    do: reason |> :file.format_error() |> to_string()

  defp format_reason(reason), do: inspect(reason)
end
