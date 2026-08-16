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
    visible: [],
    board: [],
    filter: {:top_priority, 25},
    sort: :default,
    search: "",
    cursor: nil,
    revision: 0,
    last_error: nil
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
    :date_newest,
    :date_oldest,
    :title_asc,
    :title_desc
  ]
  @statuses Core.Status.all()

  @doc "The empty snapshot, for components hydrating before the store publishes."
  def initial, do: @initial

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  @doc "The retained snapshot (eventually consistent; use `sync/0` in tests)."
  def get_state, do: Scenic.PubSub.get(Sources.todos())

  @doc "A synchronous read that also flushes queued casts."
  def sync, do: GenServer.call(__MODULE__, :sync)

  def refresh, do: GenServer.cast(__MODULE__, :refresh)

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
  Moves the keyboard cursor.

  The mode comes from the caller because only the frontend knows which view is
  showing, and having this store read `ViewStore` would put a second store's
  state in this one's snapshot — a coupling that outlives the convenience.
  """
  def move_cursor(direction, mode) when mode in [:list, :kanban],
    do: GenServer.cast(__MODULE__, {:move_cursor, direction, mode})

  @doc "Moves the cursor's TODO one column left or right on the board."
  def move_cursor_status(steps) when steps in [-1, 1],
    do: GenServer.cast(__MODULE__, {:move_cursor_status, steps})

  # ── writes ────────────────────────────────────────────────────────────────

  def create_todo(form) when is_map(form), do: GenServer.cast(__MODULE__, {:create_todo, form})

  def set_status(uuid, status)
      when is_binary(uuid) and (is_nil(status) or status in @statuses),
      do: GenServer.cast(__MODULE__, {:set_status, uuid, status})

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

  def delete_todo(uuid) when is_binary(uuid), do: GenServer.cast(__MODULE__, {:delete_todo, uuid})

  # ── server ────────────────────────────────────────────────────────────────

  @impl GenServer
  def init(:ok) do
    Scenic.PubSub.register(Sources.todos())
    Scenic.PubSub.publish(Sources.todos(), @initial)
    send(self(), :initial_refresh)
    {:ok, %{snap: @initial, boot_tries: 0}}
  end

  @impl GenServer
  def handle_call(:sync, _from, state), do: {:reply, state.snap, state}

  @impl GenServer
  def handle_info(:initial_refresh, state) do
    cond do
      Memex.Boot.ready?() ->
        {:noreply, do_refresh(state)}

      state.boot_tries >= 120 ->
        Logger.error("TodoStore: memelex never became available; staying empty")
        {:noreply, state}

      true ->
        Process.send_after(self(), :initial_refresh, 250)
        {:noreply, %{state | boot_tries: state.boot_tries + 1}}
    end
  end

  @impl GenServer
  def handle_cast(:refresh, state), do: {:noreply, do_refresh(state)}

  def handle_cast({:set_filter, filter}, state),
    do: {:noreply, recompute(state, %{state.snap | filter: filter})}

  def handle_cast({:set_sort, sort}, state),
    do: {:noreply, recompute(state, %{state.snap | sort: sort})}

  def handle_cast({:set_search, search}, state),
    do: {:noreply, recompute(state, %{state.snap | search: search})}

  def handle_cast({:set_cursor, uuid}, state),
    do: {:noreply, publish(state, %{state.snap | cursor: uuid})}

  def handle_cast({:move_cursor, direction, :list}, state) do
    cursor = Core.Cursor.move(state.snap.cursor, state.snap.visible, direction)
    {:noreply, publish(state, %{state.snap | cursor: cursor})}
  end

  def handle_cast({:move_cursor, direction, :kanban}, state) do
    cursor = Core.Cursor.move_board(state.snap.cursor, state.snap.board, direction)
    {:noreply, publish(state, %{state.snap | cursor: cursor})}
  end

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
        {:noreply, write(state, fn -> Memex.TODOs.create(form) end)}

      {:error, message} ->
        # Validation lives here as well as in the dialog: a store must not
        # depend on its callers having been careful (pass 1's memelex notes
        # call the alternative "validation nihilism").
        {:noreply, publish(state, %{state.snap | last_error: message})}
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

  def handle_cast({:delete_todo, uuid}, state),
    do: {:noreply, write(state, fn -> Memex.TODOs.delete(uuid) end)}

  # ── internals ─────────────────────────────────────────────────────────────

  defp status_of(:untriaged), do: nil
  defp status_of(column) when is_atom(column), do: Atom.to_string(column)

  defp current_status(state, uuid) do
    case Enum.find(state.snap.all, &(&1.uuid == uuid)) do
      nil -> nil
      todo -> todo.status
    end
  end

  defp write(state, fun) do
    state =
      case fun.() do
        {:ok, _tidbit} ->
          put_in(state.snap.last_error, nil)

        {:error, message} ->
          Logger.warning("TodoStore write failed: #{message}")
          put_in(state.snap.last_error, message)
      end

    do_refresh(state)
  end

  # A read can fail the same way a write can — a malformed TidBit in a real
  # memex makes some Memelex filters raise. Surface it and keep the previous
  # snapshot rather than crash-looping the store.
  defp do_refresh(state) do
    case Memex.TODOs.fetch_all() do
      {:ok, all} ->
        # `last_error` is deliberately left alone: it belongs to whoever set
        # it, and a refresh is not an acknowledgement.
        recompute(state, %{state.snap | all: all})

      {:error, message} ->
        Logger.error("TodoStore refresh failed: #{message}")
        recompute(state, %{state.snap | last_error: message})
    end
  end

  defp recompute(state, snap) do
    visible = query(snap)
    board = Core.Kanban.columns(snap.all)

    # Resolve against the list the cursor was last valid in, so completing the
    # TODO under the cursor leaves it on whatever takes that row rather than
    # throwing it back to the top.
    cursor = Core.Cursor.resolve(snap.cursor, visible, state.snap.visible)

    publish(state, %{snap | visible: visible, board: board, cursor: cursor})
  end

  # Search runs over everything, not over the filtered subset: with the default
  # top-25 filter, searching the filtered list can only ever find what is
  # already on screen (`DEEP_DIVE.md` D10). A search is its own view of the
  # collection, and the filter resumes when it is cleared.
  defp query(%{search: ""} = snap) do
    snap.all |> Core.Query.apply(snap.filter) |> Core.Sort.apply(snap.sort)
  end

  defp query(snap) do
    snap.all |> Core.Query.search(snap.search) |> Core.Sort.apply(snap.sort)
  end

  defp publish(%{snap: old} = state, new_snap) do
    if Map.drop(new_snap, [:revision]) == Map.drop(old, [:revision]) do
      state
    else
      new_snap = %{new_snap | revision: old.revision + 1}
      Scenic.PubSub.publish(Sources.todos(), new_snap)
      %{state | snap: new_snap}
    end
  end
end
