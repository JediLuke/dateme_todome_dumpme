defmodule TodoMe.RadixCache.TodoStore do
  @moduledoc "Owns the TODO collection, its query, and its retained snapshot."

  use GenServer
  require Logger

  alias TodoMe.RadixCache.Sources
  alias TodoMe.{Core, Memex}

  @statuses Core.Status.all()

  @initial %{
    all: [],
    visible: [],
    filter: {:top_priority, 25},
    sort: :default,
    search: "",
    revision: 0,
    last_error: nil
  }

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  def get_state, do: Scenic.PubSub.get(Sources.todos())

  def refresh, do: GenServer.cast(__MODULE__, :refresh)

  def set_filter(filter)
      when filter in [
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
           ] do
    GenServer.cast(__MODULE__, {:set_filter, filter})
  end

  def set_filter({tag, count} = filter)
      when tag in [:top_priority, :newest, :oldest, :random] and is_integer(count) and
             count > 0 do
    GenServer.cast(__MODULE__, {:set_filter, filter})
  end

  def set_sort(sort)
      when sort in [
             :default,
             :priority_high,
             :priority_low,
             :date_newest,
             :date_oldest,
             :title_asc,
             :title_desc
           ] do
    GenServer.cast(__MODULE__, {:set_sort, sort})
  end

  def set_search(query) when is_binary(query),
    do: GenServer.cast(__MODULE__, {:set_search, query})

  def create_todo(%{title: title} = form) when is_binary(title) and title != "" do
    GenServer.cast(__MODULE__, {:create_todo, form})
  end

  def set_status(uuid, status)
      when is_binary(uuid) and (is_nil(status) or status in @statuses) do
    GenServer.cast(__MODULE__, {:set_status, uuid, status})
  end

  def set_priority(uuid, priority)
      when is_binary(uuid) and (is_nil(priority) or (is_integer(priority) and priority >= 1)) do
    GenServer.cast(__MODULE__, {:set_priority, uuid, priority})
  end

  @doc """
  Metadata setters save immediately.

  Changing a status, a priority or a date is a complete user action, not a
  draft — merlinex's spec is explicit that metadata has no Save button — so
  each is its own store action rather than part of the editor's form.
  """
  def set_due_date(uuid, date) when is_binary(uuid) and (is_nil(date) or is_struct(date, Date)) do
    GenServer.cast(__MODULE__, {:set_due_date, uuid, date})
  end

  def set_planned_date(uuid, date)
      when is_binary(uuid) and (is_nil(date) or is_struct(date, Date)) do
    GenServer.cast(__MODULE__, {:set_planned_date, uuid, date})
  end

  def mark_complete(uuid) when is_binary(uuid) do
    GenServer.cast(__MODULE__, {:mark_complete, uuid})
  end

  def save_description(uuid, text) when is_binary(uuid) and is_binary(text) do
    GenServer.cast(__MODULE__, {:save_description, uuid, text})
  end

  def update_todo(uuid, attrs) when is_binary(uuid) and is_map(attrs) do
    GenServer.cast(__MODULE__, {:update_todo, uuid, attrs})
  end

  def delete_todo(uuid) when is_binary(uuid) do
    GenServer.cast(__MODULE__, {:delete_todo, uuid})
  end

  def sync, do: GenServer.call(__MODULE__, :sync)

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

  def handle_cast({:set_filter, filter}, state) do
    {:noreply, recompute(state, %{state.snap | filter: filter})}
  end

  def handle_cast({:set_sort, sort}, state) do
    {:noreply, recompute(state, %{state.snap | sort: sort})}
  end

  def handle_cast({:set_search, search}, state) do
    {:noreply, recompute(state, %{state.snap | search: search})}
  end

  def handle_cast({:create_todo, form}, state) do
    {:noreply, write(state, fn -> Memex.TODOs.create(form) end)}
  end

  def handle_cast({:set_status, uuid, status}, state) do
    {:noreply, write(state, fn -> Memex.TODOs.set_status(uuid, status) end)}
  end

  def handle_cast({:set_priority, uuid, priority}, state) do
    {:noreply, write(state, fn -> Memex.TODOs.set_priority(uuid, priority) end)}
  end

  def handle_cast({:set_due_date, uuid, date}, state) do
    {:noreply, write(state, fn -> Memex.TODOs.set_due_date(uuid, date) end)}
  end

  def handle_cast({:set_planned_date, uuid, date}, state) do
    {:noreply, write(state, fn -> Memex.TODOs.set_planned_date(uuid, date) end)}
  end

  def handle_cast({:mark_complete, uuid}, state) do
    {:noreply, write(state, fn -> Memex.TODOs.mark_complete(uuid) end)}
  end

  def handle_cast({:save_description, uuid, text}, state) do
    {:noreply, write(state, fn -> Memex.TODOs.set_description(uuid, text) end)}
  end

  def handle_cast({:update_todo, uuid, attrs}, state) do
    {:noreply, write(state, fn -> Memex.TODOs.update_details(uuid, attrs) end)}
  end

  def handle_cast({:delete_todo, uuid}, state) do
    {:noreply, write(state, fn -> Memex.TODOs.delete(uuid) end)}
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
  # memex makes some Memelex filters raise. Surface it as `last_error` and keep
  # the previous snapshot rather than crash-looping the store.
  defp do_refresh(state) do
    case Memex.TODOs.fetch_all() do
      {:ok, all} ->
        # `last_error` is deliberately left alone: it is owned by whoever set
        # it (a failed write), and a refresh is not an acknowledgement.
        recompute(state, %{state.snap | all: all})

      {:error, message} ->
        Logger.error("TodoStore refresh failed: #{message}")
        recompute(state, %{state.snap | last_error: message})
    end
  end

  defp recompute(state, snap) do
    visible =
      snap.all
      |> Core.Query.apply(snap.filter)
      |> Core.Query.search(snap.search)
      |> Core.Sort.apply(snap.sort)

    publish(state, %{snap | visible: visible})
  end

  defp publish(%{snap: old_snap} = state, new_snap) do
    if Map.drop(new_snap, [:revision]) == Map.drop(old_snap, [:revision]) do
      state
    else
      new_snap = %{new_snap | revision: old_snap.revision + 1}
      Scenic.PubSub.publish(Sources.todos(), new_snap)
      %{state | snap: new_snap}
    end
  end
end
