defmodule TodoMe.RadixCache.ViewStoreTest do
  @moduledoc """
  The chrome store's action vocabulary. No memex is needed — ViewStore holds
  decisions, not data — but Scenic.PubSub must be running for it to register.
  """
  use ExUnit.Case, async: false

  alias TodoMe.RadixCache.{Sources, ViewStore}

  setup do
    case GenServer.whereis(Scenic.PubSub) do
      nil -> start_supervised!(%{id: Scenic.PubSub, start: {Scenic.PubSub, :start_link, [[]]}})
      _running -> :ok
    end

    case Process.whereis(ViewStore) do
      nil -> start_supervised!(ViewStore)
      _running -> reset_view()
    end

    :ok
  end

  defp reset_view do
    ViewStore.show_list()
    ViewStore.close_dialog()
    ViewStore.close_details()
    ViewStore.set_focus(:list)
    ViewStore.clear_status()
    ViewStore.sync()
  end

  test "starts on the list with nothing open" do
    view = ViewStore.sync()
    assert view.mode == :list
    assert view.selected_uuid == nil
    assert view.dialog == nil
    assert view.focus == :list
    refute view.editing?
  end

  test "toggling switches modes both ways" do
    ViewStore.toggle_mode()
    assert ViewStore.sync().mode == :kanban
    ViewStore.toggle_mode()
    assert ViewStore.sync().mode == :list
  end

  test "opening details keeps the keyboard on the list" do
    # The cursor and the open TODO are different things: navigating while the
    # details pane is open is the point of the split view.
    ViewStore.open_details("todo-1")
    view = ViewStore.sync()
    assert view.selected_uuid == "todo-1"
    assert view.focus == :list
  end

  test "closing details leaves edit mode and returns focus if it had it" do
    ViewStore.open_details("todo-1")
    ViewStore.set_editing(true)
    assert ViewStore.sync().focus == :details

    ViewStore.close_details()
    view = ViewStore.sync()
    assert view.selected_uuid == nil
    refute view.editing?
    assert view.focus == :list
  end

  test "a field releases focus only while it still holds it" do
    ViewStore.open_details("todo-1")
    ViewStore.set_focus(:subtask)
    ViewStore.release_focus(:subtask)
    assert ViewStore.sync().focus == :list

    # A click already moved the keyboard on; the late release must not undo it.
    ViewStore.set_focus(:search)
    ViewStore.release_focus(:subtask)
    assert ViewStore.sync().focus == :search
  end

  test "closing details takes the keyboard back from the subtask field" do
    ViewStore.open_details("todo-1")
    ViewStore.set_focus(:subtask)
    ViewStore.close_details()
    assert ViewStore.sync().focus == :list
  end

  # QA B-196: make subtask of… has a focus of its own, and leaving one pane
  # field for the other must not let the old one's late release undo it.
  test "make subtask of… holds its own focus, and the pane's two fields hand over" do
    ViewStore.open_details("todo-1")
    ViewStore.set_focus(:parent_pick)
    ViewStore.set_focus(:subtask)
    ViewStore.release_focus(:parent_pick)
    assert ViewStore.sync().focus == :subtask

    ViewStore.set_focus(:parent_pick)
    ViewStore.close_details()
    assert ViewStore.sync().focus == :list
  end

  test "editing is refused when nothing is open" do
    ViewStore.close_details()
    ViewStore.set_editing(true)
    refute ViewStore.sync().editing?
  end

  test "a dialog takes focus and gives it back" do
    ViewStore.open_dialog(:new_todo)
    view = ViewStore.sync()
    assert view.dialog == :new_todo
    assert view.focus == :dialog

    ViewStore.close_dialog()
    view = ViewStore.sync()
    assert view.dialog == nil
    assert view.focus == :list
  end

  # QA B-098: a confirm opened from the TODO menu over the editor gave the
  # keyboard to the list, and typing into the still-open editor was lost.
  test "a dialog closed over the open editor gives focus back to the editor" do
    ViewStore.open_details("todo-9")
    ViewStore.set_editing(true)
    ViewStore.confirm_delete("todo-9")
    assert ViewStore.sync().focus == :dialog

    ViewStore.close_dialog()
    view = ViewStore.sync()
    assert view.editing?
    assert view.focus == :details

    # Once the editor is gone (the TODO was deleted), the list has it.
    ViewStore.confirm_delete("todo-9")
    ViewStore.close_details()
    ViewStore.close_dialog()
    assert ViewStore.sync().focus == :list
  end

  test "the retained snapshot catches up with the store" do
    ViewStore.open_details("todo-7")
    ViewStore.sync()

    # get_state/0 reads ETS, which publish/2 fills asynchronously — so it is
    # eventually consistent with sync/0, never instantly.
    assert eventually(fn -> ViewStore.get_state().selected_uuid == "todo-7" end)
    assert Scenic.PubSub.get(Sources.view()).selected_uuid == "todo-7"
  end

  test "a status message appears and can be cleared" do
    ViewStore.show_status("saved", :info)
    assert %{text: "saved", severity: :info} = ViewStore.sync().status_message

    ViewStore.clear_status()
    assert ViewStore.sync().status_message == nil
  end

  test "a newer message survives an older message's clear timer" do
    ViewStore.show_status("first")
    ViewStore.show_status("second")
    # The stale timer for "first" must not erase "second"; the ref stamped on
    # each message is what makes that safe.
    send(Process.whereis(ViewStore), {:clear_status, make_ref()})
    assert ViewStore.sync().status_message.text == "second"
  end

  # QA B-023: the tools bar amends the dialog's "Created" once the write has
  # landed, and must never overwrite whatever came after it.
  test "an amendment replaces only the message it names" do
    ViewStore.show_status("Created \"A\"")
    ViewStore.amend_status("Created \"A\"", "Created \"A\": hidden")
    assert %{text: "Created \"A\": hidden", severity: :info} = ViewStore.sync().status_message

    ViewStore.show_status("something newer", :warning)
    ViewStore.amend_status("Created \"A\"", "stale")
    assert %{text: "something newer", severity: :warning} = ViewStore.sync().status_message

    ViewStore.clear_status()
    ViewStore.amend_status("Created \"A\"", "stale")
    assert ViewStore.sync().status_message == nil
  end

  # T-161: a stale `Moved "X" down to row N` is withdrawn, never a newer line.
  test "a guarded clear clears only the message it names" do
    ViewStore.show_status("Moved \"A\" down to row 9")
    ViewStore.show_status("something newer")
    ViewStore.clear_status("Moved \"A\" down to row 9")
    assert %{text: "something newer"} = ViewStore.sync().status_message

    ViewStore.clear_status("something newer")
    assert ViewStore.sync().status_message == nil
  end

  # QA B-123 (Q-031): unsaved text in the pane holds it on its TODO.
  test "opening another TODO is refused while the pane holds unsaved text" do
    ViewStore.open_details("a")
    ViewStore.set_pane_unsaved("a", true)
    ViewStore.open_details("b")
    view = ViewStore.sync()
    assert view.selected_uuid == "a"
    assert view.status_message.text == ViewStore.switch_refused_text()

    ViewStore.set_editing(true)
    ViewStore.open_details("a")
    view = ViewStore.sync()
    assert view.pane_unsaved?
    assert view.editing?, "reopening the TODO being edited closed the editor"

    ViewStore.set_pane_unsaved("a", false)
    ViewStore.open_details("b")
    assert ViewStore.sync().selected_uuid == "b"
  end

  # QA B-168: the pane hands the keyboard back on each held open, and a
  # second refusal repeats the same status line, so it is counted.
  test "every open held back by unsaved text is counted" do
    ViewStore.open_details("a")
    ViewStore.set_pane_unsaved("a", true)
    held = ViewStore.sync().held_opens
    ViewStore.open_details("b")
    assert ViewStore.sync().held_opens == held + 1
    ViewStore.open_details("b")
    assert ViewStore.sync().held_opens == held + 2
    ViewStore.open_details("a")
    assert ViewStore.sync().held_opens == held + 3

    ViewStore.set_pane_unsaved("a", false)
    ViewStore.open_details("b")
    assert ViewStore.sync().held_opens == held + 3
  end

  test "a stale unsaved report is ignored, and closing the pane clears it" do
    ViewStore.open_details("a")
    ViewStore.set_pane_unsaved("z", true)
    refute ViewStore.sync().pane_unsaved?

    ViewStore.set_pane_unsaved("a", true)
    ViewStore.close_details()
    refute ViewStore.sync().pane_unsaved?
    ViewStore.open_details("b")
    assert ViewStore.sync().selected_uuid == "b"
  end

  test "invalid values are rejected at the API edge" do
    assert_raise FunctionClauseError, fn -> ViewStore.set_focus(:nowhere) end
    assert_raise FunctionClauseError, fn -> ViewStore.open_dialog(:whatever) end
    assert_raise FunctionClauseError, fn -> ViewStore.show_status("x", :critical) end
  end

  defp eventually(fun, tries \\ 50) do
    cond do
      fun.() -> true
      tries == 0 -> false
      true -> Process.sleep(10) and eventually(fun, tries - 1)
    end
  end

  describe "the window's × asks first (QA B-434, old Q-075)" do
    test "ask_quit covers what was up, and closing it puts that back" do
      ViewStore.open_dialog(:new_todo)
      ViewStore.ask_quit()
      view = ViewStore.sync()
      assert view.dialog == :confirm_quit
      assert view.focus == :dialog

      # A second ask while it is up changes nothing it would put back.
      ViewStore.ask_quit()
      assert ViewStore.sync().quit_return == %{dialog: :new_todo, focus: :dialog}

      ViewStore.close_dialog()
      view = ViewStore.sync()
      assert view.dialog == :new_todo
      assert view.focus == :dialog
      assert view.quit_return == nil
      ViewStore.close_dialog()
    end

    test "the editor's focus comes back; a pane field's goes to the list for the pane" do
      ViewStore.set_focus(:details)
      ViewStore.ask_quit()
      ViewStore.close_dialog()
      assert %{dialog: nil, focus: :details} = ViewStore.sync()

      ViewStore.set_focus(:subtask)
      ViewStore.ask_quit()
      ViewStore.close_dialog()
      assert %{dialog: nil, focus: :list} = ViewStore.sync()
    end

    test "a New TODO draft's report counts as unsaved for the window's × (T-45 part 2)" do
      refute TodoMe.GUI.CloseGuard.unsaved?(ViewStore.sync())

      ViewStore.set_new_todo_unsaved(true)
      view = ViewStore.sync()
      assert view.new_todo_unsaved?
      assert TodoMe.GUI.CloseGuard.unsaved?(view)

      ViewStore.set_new_todo_unsaved(false)
      refute TodoMe.GUI.CloseGuard.unsaved?(ViewStore.sync())
    end
  end
  describe "Esc on a changed edit asks first (Merlinex M-432, Q-028)" do
    test "ask_discard_edit asks over the editor; Keep editing gives it back the keyboard" do
      ViewStore.open_details("todo-1")
      ViewStore.set_editing(true)
      ViewStore.ask_discard_edit()
      assert %{dialog: :confirm_discard_edit, focus: :dialog, editing?: true} = ViewStore.sync()

      ViewStore.close_dialog()
      assert %{dialog: nil, focus: :details, editing?: true} = ViewStore.sync()
    end

    test "discard_edit closes the question and the editor" do
      ViewStore.open_details("todo-1")
      ViewStore.set_editing(true)
      ViewStore.ask_discard_edit()
      ViewStore.discard_edit()

      assert %{dialog: nil, focus: :details, editing?: false, selected_uuid: "todo-1"} =
               ViewStore.sync()
    end

    test "nothing is asked outside the editor or over another dialog" do
      ViewStore.open_details("todo-1")
      ViewStore.ask_discard_edit()
      assert %{dialog: nil, editing?: false} = ViewStore.sync()

      ViewStore.set_editing(true)
      ViewStore.open_dialog(:help)
      ViewStore.ask_discard_edit()
      assert %{dialog: :help} = ViewStore.sync()

      # Discard answers only its own question.
      ViewStore.discard_edit()
      assert %{dialog: :help, editing?: true} = ViewStore.sync()
    end
  end
end
