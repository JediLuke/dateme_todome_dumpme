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

  @doc "Keeps `carry` as the unsaved Edit of the TODO `uuid`."
  def put(uuid, %{} = carry) when is_binary(uuid), do: GenServer.cast(__MODULE__, {:put, uuid, carry})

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
  def handle_cast({:put, uuid, carry}, state) do
    {:noreply, state |> put_in([:drafts, uuid], carry) |> schedule_save()}
  end

  def handle_cast({:drop, uuid}, %{drafts: drafts, save_timer: timer} = state) when is_map_key(drafts, uuid) do
    if timer, do: Process.cancel_timer(timer)
    drafts = Map.delete(drafts, uuid)
    write(drafts)
    {:noreply, %{state | drafts: drafts, save_timer: nil}}
  end

  def handle_cast({:drop, _uuid}, state), do: {:noreply, state}

  @impl true
  def handle_call({:get, uuid}, _from, state), do: {:reply, Map.get(state.drafts, uuid), state}

  @impl true
  def handle_info(:save, state) do
    write(state.drafts)
    {:noreply, %{state | save_timer: nil}}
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
      %{} = drafts -> drafts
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
