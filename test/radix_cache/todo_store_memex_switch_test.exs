defmodule TodoMe.RadixCache.TodoStoreMemexSwitchTest do
  @moduledoc """
  The store follows a memex switch made by its host (Merlinex's Open, New and
  Close Memex: `Memelex.deactivate/0`, then `Memelex.load_env/1`), so it never
  shows, opens or writes the old memex's TODOs (Merlinex M-131). Both memexes
  are throwaway directories under the system tmp dir.
  """
  use TodoMe.TestHelpers.MemexCase, async: false

  # The next module's boot loads its own memex only when none is open
  # (`Boot.start!/0`), and this module's directory is deleted after it: the
  # memex this module loaded itself is closed first (registered after the
  # case's, so it runs before the case stops TodoMe).
  setup_all do
    on_exit(fn -> if Memelex.current_environment() != nil, do: :ok = Memelex.deactivate() end)
    :ok
  end

  setup %{memex_directory: first} do
    second =
      Path.join(System.tmp_dir!(), "todome_switch_#{System.unique_integer([:positive])}")

    File.mkdir_p!(second)

    on_exit(fn -> File.rm_rf(second) end)

    clear_todos!()
    TodoStore.pin(nil)
    ViewStore.close_details()
    TodoStore.set_filter(:all)
    TodoStore.sync()
    %{first: first, second: second}
  end

  # As Merlinex's `switch_memex/4`: close the open memex, if any, then load.
  defp switch_to(name, directory) do
    if Memelex.current_environment() != nil, do: :ok = Memelex.deactivate()
    :ok = Memelex.load_env(Memelex.new_environment(%{name: name, memex_directory: directory}))
    # The wiki opens after `load_env/1` returns; a user waits for it too.
    wait_until(&TodoMe.Memex.Boot.ready?/0, 10_000)
    TodoStore.sync()
  end

  defp titles(snapshot), do: snapshot.all |> Enum.map(& &1.title) |> Enum.sort()

  test "a switch shows the new memex's TODOs only, and drops the open one", ctx do
    create_todo!(%{title: "in the first memex"})
    [first_todo] = TodoStore.sync().all
    TodoStore.pin(first_todo.uuid)
    assert TodoStore.sync().cursor == first_todo.uuid

    switch_to("TodoMeSwitchB", ctx.second)
    wait_until(fn -> titles(TodoStore.sync()) == [] end, 10_000)
    snapshot = TodoStore.sync()
    assert snapshot.cursor == nil

    create_todo!(%{title: "in the second memex"})
    wait_until(fn -> titles(TodoStore.sync()) == ["in the second memex"] end, 10_000)

    # Back to the first: its TODO is there again, the second's is not.
    switch_to("TodoMeCase", ctx.first)
    wait_until(fn -> titles(TodoStore.sync()) == ["in the first memex"] end, 10_000)
  end

  test "closing the memex empties the store; reopening reads it again", ctx do
    create_todo!(%{title: "kept on disk"})
    wait_until(fn -> titles(TodoStore.sync()) == ["kept on disk"] end, 10_000)

    :ok = Memelex.deactivate()
    wait_until(fn -> titles(TodoStore.sync()) == [] end, 10_000)

    switch_to("TodoMeCase", ctx.first)
    wait_until(fn -> titles(TodoStore.sync()) == ["kept on disk"] end, 10_000)
  end

  # The list pane says "No memex is open" from this, not "No TODOs yet /
  # press n" (Merlinex M-398 F-314): an empty list alone can't tell the two.
  test "the snapshot says whether a memex is open, and says so again on reopening", ctx do
    assert TodoStore.sync().memex? == true

    :ok = Memelex.deactivate()
    wait_until(fn -> TodoStore.sync().memex? == false end, 10_000)
    assert TodoStore.sync().all == []

    switch_to("TodoMeCase", ctx.first)
    wait_until(fn -> TodoStore.sync().memex? == true end, 10_000)
  end

  test "the filter the user chose survives a switch", ctx do
    TodoStore.set_filter(:all)
    switch_to("TodoMeSwitchB", ctx.second)
    wait_until(fn -> TodoStore.sync().all == [] end, 10_000)
    assert TodoStore.sync().filter == :all

    switch_to("TodoMeCase", ctx.first)
    await_store_ready!()
  end

  # The details pane of a TODO from the memex that was open (Merlinex M-136).
  defp open_pane!(title) do
    create_todo!(%{title: title})
    wait_until(fn -> titles(TodoStore.sync()) == [title] end, 10_000)
    [todo] = TodoStore.sync().all
    ViewStore.open_details(todo.uuid)
    ViewStore.set_pane_unsaved(todo.uuid, true)
    assert %{selected_uuid: uuid, pane_unsaved?: true} = ViewStore.sync()
    assert uuid == todo.uuid
    todo
  end

  test "a switch closes the open TODO's pane, and switching back leaves it closed", ctx do
    open_pane!("open when the memex changed")

    switch_to("TodoMeSwitchB", ctx.second)
    wait_until(fn -> ViewStore.sync().selected_uuid == nil end, 10_000)
    assert %{editing?: false, pane_unsaved?: false} = ViewStore.sync()

    switch_to("TodoMeCase", ctx.first)
    wait_until(fn -> titles(TodoStore.sync()) == ["open when the memex changed"] end, 10_000)
    assert ViewStore.sync().selected_uuid == nil
  end

  test "closing the memex closes the open TODO's pane", ctx do
    open_pane!("open when the memex closed")

    :ok = Memelex.deactivate()
    wait_until(fn -> ViewStore.sync().selected_uuid == nil end, 10_000)
    assert ViewStore.sync().pane_unsaved? == false

    switch_to("TodoMeCase", ctx.first)
    await_store_ready!()
  end

  test "a reload of the same memex (an import) keeps the open TODO's pane" do
    todo = open_pane!("open during an import")

    ViewStore.memex_changed()
    assert %{selected_uuid: uuid, pane_unsaved?: true} = ViewStore.sync()
    assert uuid == todo.uuid
  end

  # The New TODO dialog with typed text, shown (Merlinex M-383, F-300).
  defp open_new_todo_draft! do
    ViewStore.open_dialog(:new_todo)
    ViewStore.set_new_todo_unsaved(true)
    assert %{dialog: :new_todo, new_todo_unsaved?: true} = ViewStore.sync()
    ViewStore.sync().new_todo_draft_epoch
  end

  test "a switch closes the New TODO dialog and throws its draft away", ctx do
    epoch = open_new_todo_draft!()

    switch_to("TodoMeSwitchB", ctx.second)
    wait_until(fn -> ViewStore.sync().dialog == nil end, 10_000)
    assert %{focus: :list, new_todo_unsaved?: false} = ViewStore.sync()
    assert ViewStore.sync().new_todo_draft_epoch > epoch

    switch_to("TodoMeCase", ctx.first)
    await_store_ready!()
  end

  test "closing the memex closes the New TODO dialog, and New TODO stays shut until one opens",
       ctx do
    epoch = open_new_todo_draft!()

    :ok = Memelex.deactivate()
    wait_until(fn -> ViewStore.sync().dialog == nil end, 10_000)
    assert %{new_todo_unsaved?: false} = ViewStore.sync()
    assert ViewStore.sync().new_todo_draft_epoch > epoch

    # n, the + New TODO button, a calendar day and a subtask all ask here.
    ViewStore.open_dialog(:new_todo)
    ViewStore.open_new_todo(%{due_date: ~D[2026-12-02]})
    assert %{dialog: nil, status_message: %{text: text}} = ViewStore.sync()
    assert text =~ "No memex is open"

    switch_to("TodoMeCase", ctx.first)
    await_store_ready!()
    ViewStore.open_dialog(:new_todo)
    assert ViewStore.sync().dialog == :new_todo
    ViewStore.close_dialog()
  end

  test "a reload of the same memex (an import) keeps the New TODO dialog" do
    epoch = open_new_todo_draft!()

    ViewStore.memex_changed()
    assert %{dialog: :new_todo, new_todo_unsaved?: true} = ViewStore.sync()
    assert ViewStore.sync().new_todo_draft_epoch == epoch
    ViewStore.close_dialog()
  end
end
