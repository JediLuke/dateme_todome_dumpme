defmodule TodoMe.RadixCache.ViewStore do
  @moduledoc """
  Owns TodoMe's retained UI-chrome snapshot: which view is showing, which TODO
  is open, who has the keyboard, which overlay is up, the theme mode (night
  or day, T-53), and the transient status message.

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

  alias TodoMe.Memex
  alias TodoMe.RadixCache.{SettingsFile, Sources}

  @status_clear_after_ms 4_000

  @switch_refused "Unable to switch TODO: editing in progress"

  @initial %{
    mode: :list,
    selected_uuid: nil,
    editing?: false,
    focus: :list,
    dialog: nil,
    # The TODO a confirm asks about, when the dialog itself can't read it
    # from the selection: the list's space completes, and `x` deletes, the
    # cursor's TODO without opening it (QA B-076, B-092). Cleared with the
    # dialog.
    dialog_target: nil,
    # What the New TODO dialog opens holding, when something asked for it:
    # the calendar opens it with the clicked day as the due date. Cleared
    # with the dialog. A decision, not a draft — the draft stays in the
    # dialog.
    new_todo_defaults: %{},
    # Bumped to throw away the New TODO dialog's parked draft (QA Q-006: Esc
    # and a click outside park it). A signal, not the draft itself, which
    # stays in the dialog; the stores' reset path is the only caller.
    new_todo_draft_epoch: 0,
    # The open TODO's pane holds text nobody has saved: an editor with
    # changes, or a half-typed subtask. While it does, opening another TODO
    # is refused with a status line rather than throwing the text away (QA
    # B-123, Q-031). A fact the pane reports; the text stays in the pane.
    pane_unsaved?: false,
    # The New TODO dialog holds a draft with text in it, shown or parked
    # (T-45 part 2): the window's × asks before it throws it away. A fact
    # the dialog reports; the draft stays in the dialog.
    new_todo_unsaved?: false,
    # Bumped by every open that `pane_unsaved?` holds back (refused, or the
    # TODO already open). The press that tried it blurred the field being
    # typed in; on a bump the pane hands it the keyboard back (QA B-168). A
    # count, since a second refusal repeats the same status line. A press
    # that opens nothing (a list caret) bumps it too (QA B-181).
    held_opens: 0,
    # Where "Keep editing" goes back to when the window's × asked first
    # (QA B-434, old Q-075): the dialog and the focus the question covered,
    # so an editor, a half-typed subtask or the New TODO dialog carry on as
    # they were. Set only while `dialog` is `:confirm_quit`.
    quit_return: nil,
    # Night or day (T-53), saved with the settings. The root scene hands it
    # to `TodoMe.GUI.Theme.put_mode/1`, which every `draw/2` reads.
    theme: :night,
    status_message: nil
  }

  @dialogs [:new_todo, :help, :confirm_delete, :confirm_quit, :confirm_discard_edit]
  @no_memex "No memex is open: open one to make a TODO"
  @focuses [:list, :search, :details, :dialog, :subtask, :parent_pick, :blocker_pick]

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  @doc "The retained snapshot (eventually consistent; use `sync/0` in tests)."
  def get_state, do: Scenic.PubSub.get(Sources.view())

  @doc "A synchronous read that also flushes queued casts."
  def sync, do: GenServer.call(__MODULE__, :sync)

  # ── view mode ─────────────────────────────────────────────────────────────

  def show_list, do: GenServer.cast(__MODULE__, {:set_mode, :list})
  def show_kanban, do: GenServer.cast(__MODULE__, {:set_mode, :kanban})
  def show_calendar, do: GenServer.cast(__MODULE__, {:set_mode, :calendar})
  def toggle_mode, do: GenServer.cast(__MODULE__, :toggle_mode)

  @doc "Calendar from anywhere; back to the list from the calendar."
  def toggle_calendar, do: GenServer.cast(__MODULE__, :toggle_calendar)

  # ── theme ─────────────────────────────────────────────────────────────────

  @doc """
  Switches the theme mode and saves it, so a restart keeps it (T-53).
  Only `:night` and `:day`.
  """
  def set_theme(mode) when mode in [:night, :day],
    do: GenServer.cast(__MODULE__, {:set_theme, mode})

  # ── selection ─────────────────────────────────────────────────────────────

  def open_details(uuid) when is_binary(uuid),
    do: GenServer.cast(__MODULE__, {:open_details, uuid})

  def close_details, do: GenServer.cast(__MODULE__, :close_details)

  @doc """
  A memex was loaded or closed (the host's Open / New / Close Memex, or an
  import). When the open memex is no longer the one this store last saw, the
  open TODO belonged to the old one, so its pane closes, unsaved text with
  it: nothing in it can be saved to a memex that is not open (Merlinex
  M-136). An import into the same memex keeps the pane.
  """
  def memex_changed, do: GenServer.cast(__MODULE__, :memex_changed)

  def set_editing(value) when is_boolean(value),
    do: GenServer.cast(__MODULE__, {:set_editing, value})

  @doc """
  The pane showing `uuid` reports whether it holds unsaved text. A report
  about a TODO that is no longer open is stale and ignored.
  """
  def set_pane_unsaved(uuid, value) when is_binary(uuid) and is_boolean(value),
    do: GenServer.cast(__MODULE__, {:set_pane_unsaved, uuid, value})

  @doc "The New TODO dialog reports whether its draft holds text (T-45 part 2)."
  def set_new_todo_unsaved(value) when is_boolean(value),
    do: GenServer.cast(__MODULE__, {:set_new_todo_unsaved, value})

  @doc "The status line a refused switch shows (QA Q-031)."
  def switch_refused_text, do: @switch_refused

  @doc """
  Whether `open_details(uuid)` would be refused, read from the retained
  snapshot: a press that also moves the cursor leaves it where it was, so
  the highlight never parts from the pane (QA B-123).
  """
  def switch_refused?(uuid) do
    case get_state() do
      %{pane_unsaved?: true, selected_uuid: open} when is_binary(open) -> uuid != open
      _view -> false
    end
  end

  @doc """
  A press that opened nothing, such as a list caret, blurred whatever field
  was being typed in: the pane hands it the keyboard back, as it does after
  a held open (QA B-181).
  """
  def keep_typing, do: GenServer.cast(__MODULE__, :keep_typing)

  # ── focus and overlays ────────────────────────────────────────────────────

  def set_focus(target) when target in @focuses,
    do: GenServer.cast(__MODULE__, {:set_focus, target})

  @doc """
  Gives the keyboard back to the list, but only if `target` still holds it.

  For a field reporting that it lost focus: by the time that lands, a click
  may already have moved focus somewhere else, which must not be undone.
  """
  def release_focus(target) when target in @focuses,
    do: GenServer.cast(__MODULE__, {:release_focus, target})

  def open_dialog(dialog) when dialog in @dialogs,
    do: GenServer.cast(__MODULE__, {:open_dialog, dialog})

  @doc "Opens the New TODO dialog with `defaults` (e.g. `%{due_date: date}`) filled in."
  def open_new_todo(defaults) when is_map(defaults),
    do: GenServer.cast(__MODULE__, {:open_new_todo, defaults})

  @doc "Asks whether to complete `uuid`'s open subtasks with it (`ConfirmComplete`)."
  def confirm_complete(uuid) when is_binary(uuid),
    do: GenServer.cast(__MODULE__, {:confirm, :confirm_complete, uuid})

  @doc """
  Asks whether to delete `uuid` (`ConfirmDelete`) without opening it, so
  changing your mind leaves the view as it was (QA B-092).
  """
  def confirm_delete(uuid) when is_binary(uuid),
    do: GenServer.cast(__MODULE__, {:confirm, :confirm_delete, uuid})

  def close_dialog, do: GenServer.cast(__MODULE__, :close_dialog)

  @doc """
  The window's × found unsaved text: asks "Quit TodoMe?" over whatever is
  showing (`ConfirmQuit`). "Keep editing" (`close_dialog/0`) puts back the
  dialog and the focus it covered (QA B-434, old Q-075).
  """
  def ask_quit, do: GenServer.cast(__MODULE__, :ask_quit)

  @doc """
  Esc or Cancel found a changed draft in the details editor: asks "Discard
  your edit?" over it (`ConfirmQuit`, Merlinex M-432). "Keep editing"
  (`close_dialog/0`) hands the editor its keyboard back; "Discard" is
  `discard_edit/0`.
  """
  def ask_discard_edit, do: GenServer.cast(__MODULE__, :ask_discard_edit)

  @doc "Closes the \"Discard your edit?\" question and the editor, draft and all."
  def discard_edit, do: GenServer.cast(__MODULE__, :discard_edit)

  @doc "Throws away the New TODO dialog's parked draft."
  def discard_new_todo_draft, do: GenServer.cast(__MODULE__, :discard_new_todo_draft)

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

  @doc """
  Clears the status line only while it still reads `expected`, as
  `amend_status/2` replaces it: a newer message is never cleared.
  """
  def clear_status(expected) when is_binary(expected),
    do: GenServer.cast(__MODULE__, {:clear_status, expected})

  @doc """
  Replaces the status line's text, keeping its severity, but only while it
  still reads `expected`: an amendment that arrives late never overwrites a
  newer message. Restarts the clear timer.
  """
  def amend_status(expected, text) when is_binary(expected) and is_binary(text),
    do: GenServer.cast(__MODULE__, {:amend_status, expected, text})

  # ── server ────────────────────────────────────────────────────────────────

  @impl GenServer
  def init(:ok) do
    # The saved mode is in the first snapshot, so the root scene never
    # draws in the other one.
    view = %{@initial | theme: Map.get(SettingsFile.load(), :theme, :night)}

    Scenic.PubSub.register(Sources.view())
    Scenic.PubSub.publish(Sources.view(), view)
    {:ok, %{view: view, status_ref: nil, memex: Memex.Boot.open_directory()}}
  end

  @impl GenServer
  def handle_call(:sync, _from, state), do: {:reply, state.view, state}

  @impl GenServer
  def handle_cast({:set_mode, mode}, state) do
    {:noreply, publish(state, %{state.view | mode: mode})}
  end

  def handle_cast(:toggle_calendar, state) do
    mode = if state.view.mode == :calendar, do: :list, else: :calendar
    {:noreply, publish(state, %{state.view | mode: mode})}
  end

  # Tab keeps cycling only list ↔ kanban; from the calendar it returns to the
  # list rather than to the board, because the list is home.
  def handle_cast(:toggle_mode, state) do
    mode = if state.view.mode == :list, do: :kanban, else: :list
    {:noreply, publish(state, %{state.view | mode: mode})}
  end

  # Every route that opens a TODO comes through here (a row, a card, the
  # calendar, a link, "↳ parent", a subtask row), so this is the one guard.
  # Reopening the TODO being edited would close the editor: it stays as it is.
  def handle_cast(
        {:open_details, uuid},
        %{view: %{pane_unsaved?: true, selected_uuid: uuid} = view} = state
      ),
      do: {:noreply, publish(state, %{view | held_opens: view.held_opens + 1})}

  def handle_cast({:open_details, uuid}, %{view: %{pane_unsaved?: true} = view} = state)
      when is_binary(view.selected_uuid) and uuid != view.selected_uuid do
    held = %{view | held_opens: view.held_opens + 1}
    {:noreply, put_status(state, held, @switch_refused, :warning)}
  end

  def handle_cast({:open_details, uuid}, state) do
    # Opening details does not take the keyboard away from the list: the
    # cursor and the open TODO are different things, and navigating with the
    # details pane open is the point of the split view.
    view = %{state.view | selected_uuid: uuid, editing?: false}
    view = if uuid != state.view.selected_uuid, do: %{view | pane_unsaved?: false}, else: view
    {:noreply, publish(state, view)}
  end

  # The New TODO dialog goes with the pane, its draft too: on a closed memex
  # its Create failed with a raw Ecto error and lost the text, and on another
  # memex it filed the text there (Merlinex M-383, F-300).
  def handle_cast(:memex_changed, %{memex: seen} = state) do
    case Memex.Boot.open_directory() do
      ^seen ->
        {:noreply, state}

      open ->
        {:noreply, state} = handle_cast(:close_details, %{state | memex: open})
        {:noreply, publish(state, without_new_todo(state.view))}
    end
  end

  def handle_cast(:close_details, state) do
    view = %{state.view | selected_uuid: nil, editing?: false, pane_unsaved?: false}

    view =
      if state.view.focus in [:details, :subtask, :parent_pick, :blocker_pick],
        do: %{view | focus: :list},
        else: view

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

  def handle_cast({:set_pane_unsaved, uuid, value}, %{view: %{selected_uuid: uuid}} = state),
    do: {:noreply, publish(state, %{state.view | pane_unsaved?: value})}

  def handle_cast({:set_pane_unsaved, _stale_uuid, _value}, state), do: {:noreply, state}

  def handle_cast({:set_new_todo_unsaved, value}, %{view: %{new_todo_unsaved?: value}} = state),
    do: {:noreply, state}

  def handle_cast({:set_new_todo_unsaved, value}, state),
    do: {:noreply, publish(state, %{state.view | new_todo_unsaved?: value})}

  def handle_cast(:keep_typing, %{view: view} = state),
    do: {:noreply, publish(state, %{view | held_opens: view.held_opens + 1})}

  def handle_cast({:set_focus, target}, state) do
    {:noreply, publish(state, %{state.view | focus: target})}
  end

  def handle_cast({:release_focus, target}, %{view: %{focus: target}} = state) do
    {:noreply, publish(state, %{state.view | focus: :list})}
  end

  def handle_cast({:release_focus, _target}, state), do: {:noreply, state}

  def handle_cast({:open_dialog, dialog}, state) do
    view = %{
      state.view
      | dialog: dialog,
        dialog_target: nil,
        focus: :dialog,
        new_todo_defaults: %{}
    }

    if dialog == :new_todo, do: new_todo(state, view), else: {:noreply, publish(state, view)}
  end

  def handle_cast({:confirm, dialog, uuid}, state) do
    view = %{
      state.view
      | dialog: dialog,
        dialog_target: uuid,
        focus: :dialog,
        new_todo_defaults: %{}
    }

    {:noreply, publish(state, view)}
  end

  def handle_cast({:open_new_todo, defaults}, state) do
    view = %{state.view | dialog: :new_todo, focus: :dialog, new_todo_defaults: defaults}
    new_todo(state, view)
  end

  def handle_cast(:discard_new_todo_draft, state) do
    view = %{state.view | new_todo_draft_epoch: state.view.new_todo_draft_epoch + 1}
    {:noreply, publish(state, view)}
  end

  def handle_cast(:ask_discard_edit, %{view: %{editing?: true, dialog: nil} = view} = state),
    do: {:noreply, publish(state, %{view | dialog: :confirm_discard_edit, focus: :dialog})}

  def handle_cast(:ask_discard_edit, state), do: {:noreply, state}

  # As Esc on an unchanged draft: the editor goes, the focus stays on the
  # details pane.
  def handle_cast(:discard_edit, %{view: %{dialog: :confirm_discard_edit} = view} = state) do
    {:noreply,
     publish(state, %{view | dialog: nil, dialog_target: nil, focus: :details, editing?: false})}
  end

  def handle_cast(:discard_edit, state), do: {:noreply, state}

  def handle_cast(:ask_quit, %{view: %{dialog: :confirm_quit}} = state), do: {:noreply, state}

  def handle_cast(:ask_quit, %{view: view} = state) do
    back = %{dialog: view.dialog, focus: view.focus}
    {:noreply, publish(state, %{view | dialog: :confirm_quit, focus: :dialog, quit_return: back})}
  end

  # A pane field (a half-typed subtask, a picker query) is handed back by
  # the pane itself, from `:list`, as after every other dialog (QA B-230):
  # the root has no way to focus it.
  def handle_cast(:close_dialog, %{view: %{dialog: :confirm_quit, quit_return: back}} = state)
      when is_map(back) do
    focus = if back.focus in [:subtask, :parent_pick, :blocker_pick], do: :list, else: back.focus

    {:noreply,
     publish(state, %{state.view | dialog: back.dialog, focus: focus, quit_return: nil})}
  end

  def handle_cast(:close_dialog, state) do
    # A dialog opened over the details editor (the TODO menu works there)
    # hands the keyboard back to the editor, not the list: `:list` left no
    # field focused, and typing was silently lost (QA B-098).
    focus =
      cond do
        state.view.focus != :dialog -> state.view.focus
        state.view.editing? and is_binary(state.view.selected_uuid) -> :details
        true -> :list
      end

    view = %{
      state.view
      | dialog: nil,
        dialog_target: nil,
        focus: focus,
        new_todo_defaults: %{},
        quit_return: nil
    }

    {:noreply, publish(state, view)}
  end

  def handle_cast({:set_theme, mode}, state) do
    state = publish(state, %{state.view | theme: mode})

    case SettingsFile.update(%{theme: mode}) do
      {:ok, _path} ->
        {:noreply, state}

      {:error, reason} ->
        text = "Could not save settings to #{SettingsFile.path()}: #{inspect(reason)}"
        {:noreply, put_status(state, text, :error)}
    end
  end

  def handle_cast({:show_status, text, severity}, state),
    do: {:noreply, put_status(state, text, severity)}

  def handle_cast(:clear_status, state) do
    {:noreply, %{publish(state, %{state.view | status_message: nil}) | status_ref: nil}}
  end

  def handle_cast(
        {:clear_status, expected},
        %{view: %{status_message: %{text: expected}}} = state
      ),
      do: handle_cast(:clear_status, state)

  def handle_cast({:clear_status, _expected}, state), do: {:noreply, state}

  def handle_cast(
        {:amend_status, expected, text},
        %{view: %{status_message: %{text: expected, severity: severity}}} = state
      ),
      do: handle_cast({:show_status, text, severity}, state)

  def handle_cast({:amend_status, _expected, _text}, state), do: {:noreply, state}

  # With no memex open (the host closed it) a TODO has nowhere to go: New
  # TODO says so instead of opening a dialog whose Create failed with a raw
  # Ecto error and lost the text (Merlinex M-393, F-309).
  defp new_todo(state, view) do
    case Memex.Boot.open_directory() do
      nil -> {:noreply, put_status(state, @no_memex, :warning)}
      _open -> {:noreply, publish(state, view)}
    end
  end

  # The New TODO dialog closes and its draft, shown or parked, is thrown away.
  defp without_new_todo(%{dialog: :new_todo} = view),
    do: without_new_todo(%{view | dialog: nil, focus: :list, new_todo_defaults: %{}})

  defp without_new_todo(view),
    do: %{view | new_todo_draft_epoch: view.new_todo_draft_epoch + 1, new_todo_unsaved?: false}

  @impl GenServer
  def handle_info({:clear_status, ref}, %{status_ref: ref} = state) do
    {:noreply, %{publish(state, %{state.view | status_message: nil}) | status_ref: nil}}
  end

  # A timer for a message that has already been replaced. Dropping it is the
  # whole point of stamping the ref.
  def handle_info({:clear_status, _stale_ref}, state), do: {:noreply, state}

  defp put_status(state, view \\ nil, text, severity) do
    ref = make_ref()
    Process.send_after(self(), {:clear_status, ref}, @status_clear_after_ms)
    # `at` lets the status bar tell it from an older `TodoStore` error, which
    # it must not hide (QA B-294), and makes a repeat of the same line news.
    message = %{text: text, severity: severity, at: System.monotonic_time(:millisecond)}
    %{publish(state, %{(view || state.view) | status_message: message}) | status_ref: ref}
  end

  # The single commit point. Publishing an identical snapshot would cost a
  # full scene diff in every subscriber for no change, so it is suppressed.
  defp publish(%{view: view} = state, view), do: state

  defp publish(state, new_view) do
    Scenic.PubSub.publish(Sources.view(), new_view)
    %{state | view: new_view}
  end
end
