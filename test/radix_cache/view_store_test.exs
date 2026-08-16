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
end
