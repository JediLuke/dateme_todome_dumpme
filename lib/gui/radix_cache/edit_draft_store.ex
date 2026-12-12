defmodule TodoMe.RadixCache.EditDraftStore do
  @moduledoc """
  What a TODO's Edit holds unsaved, kept outside the details pane so it
  outlives the app (Merlinex M-662, F-546).

  The pane's draft lived only in its own state: an app that died (a crash,
  an OOM, a power cut) took the user's typing with it, without a word,
  while Merlinex's river kept a card's draft across the same kill.

  Each entry is the pane's carry for one TODO (`:theme_carry`, the snapshot
  a Day / Night switch already puts back): the draft, the version it was
  typed on (`base`), the text in the tag, subtask and picker fields and
  where the keyboard was. The New TODO dialog keeps its draft here too,
  under the key `"new_todo_dialog"` (it has no TODO yet): its draft, tag
  text and parent query (Merlinex M-676). While the user types it is written to the file
  at most two seconds after each change, pause or not. A Save or a Cancel drops it, and the
  file is written then, at once: a dropped draft that waited for the timer
  came back after a kill as though it had never been saved (Merlinex M-659).

  Each draft remembers the memex it was typed in (the directory open at its
  put). A refresh of the TODO store that reads a memex's TODOs prunes that
  memex's drafts whose TODO is no longer there, and a start drops drafts of
  memexes whose directory is gone, so drafts of TODOs deleted elsewhere (by
  Merlinex, by memelex) or of memexes no longer used do not stay in the file
  forever (Merlinex M-675, F-560). The New TODO dialog's draft is never
  pruned by a refresh. A draft kept before drafts named their memex is
  taken into the first memex whose TODOs hold its uuid, and dropped by the
  first refresh whose memex does not.

  The file is TodoMe's own (`:todo_me, :edit_drafts_path`, else beside the
  saved defaults under the config directory). It is written aside and
  renamed, so a death mid-write leaves the last whole file. One that cannot
  be read is said: it is said, and written over by the next
  draft.
  """

  use GenServer
  require Logger

  @save_after_ms 2_000

  # ── Public API ──

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  @doc "Keeps `carry` as the unsaved Edit of the TODO `uuid`, in the memex open now."
  def put(uuid, %{} = carry), do: put(uuid, carry, TodoMe.Memex.Boot.open_directory())

  @doc "Keeps `carry` as the unsaved Edit of the TODO `uuid` of the memex at `memex` (nil: none open)."
  def put(uuid, %{} = carry, memex) when is_binary(uuid),
    do: GenServer.cast(__MODULE__, {:put, uuid, carry, memex})

  @doc """
  The TODOs of the memex at `memex` are now `uuids` (the TODO store has just
  read them all): that memex's drafts of any other uuid go, as do older
  drafts that name no memex and are not among `uuids`. The New TODO
  dialog's draft stays.
  """
  def prune(memex, uuids) when is_binary(memex),
    do: GenServer.cast(__MODULE__, {:prune, memex, MapSet.new(uuids)})

  @doc "The Edit of `uuid` was saved or cancelled: its draft goes, and the file is written at once."
  def drop(uuid) when is_binary(uuid), do: GenServer.cast(__MODULE__, {:drop, uuid})

  @doc "The kept carry for `uuid`, or `nil`."
  def get(uuid) when is_binary(uuid), do: GenServer.call(__MODULE__, {:get, uuid})

  @doc "The file the drafts are kept in."
  def path do
    Application.get_env(:todo_me, :edit_drafts_path) ||
      Path.join([config_dir(), "todome", "edit_drafts.bin"])
  end

  # ── GenServer ──

  @impl true
  def init(:ok), do: {:ok, %{drafts: load(), save_timer: nil}}

  @impl true
  def handle_cast({:put, uuid, carry, memex}, state) do
    {:noreply, state |> put_in([:drafts, uuid], {:draft, memex, carry}) |> schedule_save()}
  end

  def handle_cast({:prune, memex, uuids}, %{drafts: drafts} = state) do
    case prune_drafts(drafts, memex, uuids) do
      ^drafts -> {:noreply, state}
      pruned -> {:noreply, %{state | drafts: pruned} |> schedule_save()}
    end
  end

  def handle_cast({:drop, uuid}, %{drafts: drafts, save_timer: timer} = state) when is_map_key(drafts, uuid) do
    if timer, do: Process.cancel_timer(timer)
    drafts = Map.delete(drafts, uuid)
    write(drafts)
    {:noreply, %{state | drafts: drafts, save_timer: nil}}
  end

  def handle_cast({:drop, _uuid}, state), do: {:noreply, state}

  @impl true
  def handle_call({:get, uuid}, _from, state), do: {:reply, carry(Map.get(state.drafts, uuid)), state}

  @impl true
  def handle_info(:save, state) do
    write(state.drafts)
    {:noreply, %{state | save_timer: nil}}
  end

  defp carry({:draft, _memex, carry}), do: carry
  # A draft kept before drafts named their memex (M-675).
  defp carry(%{} = carry), do: carry
  defp carry(nil), do: nil

  @new_todo_dialog "new_todo_dialog"

  defp prune_drafts(drafts, memex, uuids) do
    drafts
    |> Enum.flat_map(fn
      {@new_todo_dialog, _} = kept -> [kept]
      {uuid, {:draft, ^memex, _}} = kept -> if MapSet.member?(uuids, uuid), do: [kept], else: []
      {_uuid, {:draft, _other, _}} = kept -> [kept]
      {uuid, %{} = carry} -> if MapSet.member?(uuids, uuid), do: [{uuid, {:draft, memex, carry}}], else: []
    end)
    |> Map.new()
  end

  # A draft of a memex whose directory is gone can never be opened again.
  defp drop_gone_memexes(drafts) do
    Map.reject(drafts, fn
      {_uuid, {:draft, memex, _}} when is_binary(memex) -> not File.dir?(memex)
      _ -> false
    end)
  end

  # The first unsaved change starts the timer and later ones ride on it, so
  # a change reaches the file at most two seconds after it was made. A timer
  # started again on each put wrote nothing while someone kept typing, and a
  # death mid-run lost the whole run (Merlinex M-690, F-570).
  defp schedule_save(%{save_timer: nil} = state),
    do: %{state | save_timer: Process.send_after(self(), :save, @save_after_ms)}

  defp schedule_save(state), do: state

  defp write(drafts) do
    file = path()
    File.mkdir_p!(Path.dirname(file))
    File.write!(file <> ".new", :erlang.term_to_binary(drafts))
    File.rename!(file <> ".new", file)
  end

  # A missing file is a first run, or no draft yet. Anything else that is
  # not a map of drafts is said and left to be written over.
  defp load do
    case File.read(path()) do
      {:ok, binary} -> decode(binary)
      {:error, :enoent} -> %{}
      {:error, reason} -> unreadable(reason)
    end
  end

  # Not `[:safe]`: the carry names the pane's fields by atom, and at boot
  # the pane's module (where those atoms live) is not loaded yet, so a safe
  # decode refused every kept draft. The file is TodoMe's own, written only
  # by `write/1`.
  defp decode(binary) do
    case :erlang.binary_to_term(binary) do
      %{} = drafts -> drop_gone_memexes(drafts)
      other -> unreadable({:not_a_map, other})
    end
  rescue
    ArgumentError -> unreadable(:not_a_term)
  end

  defp unreadable(reason) do
    Logger.warning("[EditDraftStore] Ignoring #{path()}: #{inspect(reason)}")
    %{}
  end

  defp config_dir do
    System.get_env("XDG_CONFIG_HOME") || Path.join(System.user_home!(), ".config")
  end
end
