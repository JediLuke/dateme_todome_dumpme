defmodule TodoMe.RadixCache.ViewStore do
  @moduledoc """
  Owns TodoMe's retained UI-chrome snapshot: which view is showing, which TODO
  is open, who has the keyboard, which overlay is up, and the transient status
  message.

  What is deliberately *not* here is any in-progress form. The pass-1 store
  held the new-TODO draft, so every keystroke published a view snapshot, which
  rebuilt the whole scene, which recreated the text field the user was typing
  into (`DEEP_DIVE.md` D1/D2). A draft has exactly one consumer — the
  component collecting it — and belongs there until it is submitted. The rule
  generalises: this store holds decisions, not keystrokes.

  `focus` records *intent* ("the list should have the keyboard"). The root
  scene enforces it by messaging the component that owns the input widget,
  because Scenic focus lives in the component, not in a store.
  """

  use GenServer

  alias TodoMe.RadixCache.Sources

  @status_clear_after_ms 4_000

  @initial %{
    mode: :list,
    selected_uuid: nil,
    editing?: false,
    focus: :list,
    dialog: nil,
    status_message: nil
  }

  @dialogs [:new_todo, :help, :confirm_delete]
  @focuses [:list, :search, :details, :dialog]

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  @doc "The retained snapshot (eventually consistent; use `sync/0` in tests)."
  def get_state, do: Scenic.PubSub.get(Sources.view())

  @doc "A synchronous read that also flushes queued casts."
  def sync, do: GenServer.call(__MODULE__, :sync)

  # ── view mode ─────────────────────────────────────────────────────────────

  def show_list, do: GenServer.cast(__MODULE__, {:set_mode, :list})
  def show_kanban, do: GenServer.cast(__MODULE__, {:set_mode, :kanban})
  def toggle_mode, do: GenServer.cast(__MODULE__, :toggle_mode)

  # ── selection ─────────────────────────────────────────────────────────────

  def open_details(uuid) when is_binary(uuid),
    do: GenServer.cast(__MODULE__, {:open_details, uuid})

  def close_details, do: GenServer.cast(__MODULE__, :close_details)

  def set_editing(value) when is_boolean(value),
    do: GenServer.cast(__MODULE__, {:set_editing, value})

  # ── focus and overlays ────────────────────────────────────────────────────

  def set_focus(target) when target in @focuses,
    do: GenServer.cast(__MODULE__, {:set_focus, target})

  def open_dialog(dialog) when dialog in @dialogs,
    do: GenServer.cast(__MODULE__, {:open_dialog, dialog})

  def close_dialog, do: GenServer.cast(__MODULE__, :close_dialog)

  # ── status line ───────────────────────────────────────────────────────────

  @doc """
  Shows a transient message in the status bar.

  Each message stamps a ref that is kept outside the snapshot, so a clear
  timer from an earlier message cannot erase a later one — quillex's
  `status_ref` idiom.
  """
  def show_status(text, severity \\ :info)

  def show_status(text, severity) when is_binary(text) and severity in [:info, :warning, :error],
    do: GenServer.cast(__MODULE__, {:show_status, text, severity})

  def clear_status, do: GenServer.cast(__MODULE__, :clear_status)

  # ── server ────────────────────────────────────────────────────────────────

  @impl GenServer
  def init(:ok) do
    Scenic.PubSub.register(Sources.view())
    Scenic.PubSub.publish(Sources.view(), @initial)
    {:ok, %{view: @initial, status_ref: nil}}
  end

  @impl GenServer
  def handle_call(:sync, _from, state), do: {:reply, state.view, state}

  @impl GenServer
  def handle_cast({:set_mode, mode}, state) do
    {:noreply, publish(state, %{state.view | mode: mode})}
  end

  def handle_cast(:toggle_mode, state) do
    mode = if state.view.mode == :list, do: :kanban, else: :list
    {:noreply, publish(state, %{state.view | mode: mode})}
  end

  def handle_cast({:open_details, uuid}, state) do
    # Opening details does not take the keyboard away from the list: the
    # cursor and the open TODO are different things, and navigating with the
    # details pane open is the point of the split view.
    {:noreply, publish(state, %{state.view | selected_uuid: uuid, editing?: false})}
  end

  def handle_cast(:close_details, state) do
    view = %{state.view | selected_uuid: nil, editing?: false}
    view = if state.view.focus == :details, do: %{view | focus: :list}, else: view
    {:noreply, publish(state, view)}
  end

  def handle_cast({:set_editing, value}, state) do
    # Editing is meaningless with nothing open, and silently enabling it would
    # leave the details pane rendering an editor for no record.
    if is_nil(state.view.selected_uuid) and value do
      {:noreply, state}
    else
      focus = if value, do: :details, else: state.view.focus
      {:noreply, publish(state, %{state.view | editing?: value, focus: focus})}
    end
  end

  def handle_cast({:set_focus, target}, state) do
    {:noreply, publish(state, %{state.view | focus: target})}
  end

  def handle_cast({:open_dialog, dialog}, state) do
    {:noreply, publish(state, %{state.view | dialog: dialog, focus: :dialog})}
  end

  def handle_cast(:close_dialog, state) do
    focus = if state.view.focus == :dialog, do: :list, else: state.view.focus
    {:noreply, publish(state, %{state.view | dialog: nil, focus: focus})}
  end

  def handle_cast({:show_status, text, severity}, state) do
    ref = make_ref()
    Process.send_after(self(), {:clear_status, ref}, @status_clear_after_ms)
    message = %{text: text, severity: severity}
    {:noreply, %{publish(state, %{state.view | status_message: message}) | status_ref: ref}}
  end

  def handle_cast(:clear_status, state) do
    {:noreply, %{publish(state, %{state.view | status_message: nil}) | status_ref: nil}}
  end

  @impl GenServer
  def handle_info({:clear_status, ref}, %{status_ref: ref} = state) do
    {:noreply, %{publish(state, %{state.view | status_message: nil}) | status_ref: nil}}
  end

  # A timer for a message that has already been replaced. Dropping it is the
  # whole point of stamping the ref.
  def handle_info({:clear_status, _stale_ref}, state), do: {:noreply, state}

  # The single commit point. Publishing an identical snapshot would cost a
  # full scene diff in every subscriber for no change, so it is suppressed.
  defp publish(%{view: view} = state, view), do: state

  defp publish(state, new_view) do
    Scenic.PubSub.publish(Sources.view(), new_view)
    %{state | view: new_view}
  end
end
