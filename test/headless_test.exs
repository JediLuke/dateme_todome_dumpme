defmodule TodoMe.HeadlessTest do
  use ExUnit.Case, async: false

  @moduletag :headless

  setup_all do
    old_mode = Application.get_env(:todo_me, :runtime_mode)
    old_boot = Application.get_env(:todo_me, :boot_memelex?)
    old_environment = Application.get_env(:memelex, :environment)

    Application.put_env(:todo_me, :runtime_mode, :headless)
    Application.put_env(:todo_me, :boot_memelex?, true)

    memex_dir =
      Path.join(System.tmp_dir!(), "todome_headless_#{System.unique_integer([:positive])}")

    Application.put_env(:memelex, :environment, %{
      name: "HeadlessTest",
      memex_directory: memex_dir
    })

    File.mkdir_p!(memex_dir)
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    TodoMe.Memex.Boot.await_ready!()

    on_exit(fn ->
      Application.stop(:todo_me)
      restore(:todo_me, :runtime_mode, old_mode)
      restore(:todo_me, :boot_memelex?, old_boot)
      restore(:memelex, :environment, old_environment)
      File.rm_rf(memex_dir)
    end)

    :ok
  end

  test "starts stores and public API without Scenic" do
    assert Process.whereis(TodoMe.RadixCache.TodoStore)
    assert Process.whereis(TodoMe.RadixCache.ViewStore)
    assert Process.whereis(:main_viewport) == nil

    TodoMe.RadixCache.TodoStore.set_filter(:all)
    TodoMe.RadixCache.TodoStore.sync()
    title = "from headless"
    TodoMe.create(%{title: title, description: "", priority: nil})
    TodoMe.RadixCache.TodoStore.sync()
    assert Enum.any?(TodoMe.todos(), &(&1.title == title))
  end

  test "canonical API supports search, advanced filters, full updates, and UUID navigation" do
    TodoMe.RadixCache.TodoStore.set_filter(:all)
    TodoMe.RadixCache.TodoStore.set_search("")
    TodoMe.RadixCache.TodoStore.sync()
    title = "Canonical advanced TODO"

    TodoMe.create(%{
      title: title,
      description: "find this cobalt phrase",
      priority: 3,
      status: "blocked"
    })

    # `sync/0` returns the store's own snapshot. `get_state/0` reads the
    # retained Scenic.PubSub value, which is published asynchronously, so a
    # call followed by an ETS read is a race — never assert on it directly.
    todo = Enum.find(TodoMe.RadixCache.TodoStore.sync().all, &(&1.title == title))
    assert todo
    assert todo.status == "blocked"
    # Status is persisted by Memelex itself (tidbits.status), not by TodoMe.
    assert Memelex.My.Wiki.get!(todo.uuid).status == "blocked"

    TodoMe.RadixCache.TodoStore.set_search("COBALT")
    TodoMe.RadixCache.TodoStore.sync()
    assert Enum.map(TodoMe.todos(), & &1.uuid) == [todo.uuid]

    TodoMe.RadixCache.TodoStore.update_todo(todo.uuid, %{
      title: "Canonical edited TODO",
      description: "updated",
      priority: 1,
      status: "in_progress",
      due_date: Date.add(Date.utc_today(), 10),
      planned_date: Date.utc_today()
    })

    TodoMe.RadixCache.TodoStore.set_search("")
    TodoMe.RadixCache.TodoStore.set_filter(:next_30_days)
    TodoMe.RadixCache.TodoStore.sync()

    assert Enum.any?(
             TodoMe.todos(),
             &(&1.uuid == todo.uuid and &1.title == "Canonical edited TODO")
           )

    assert Memelex.My.Wiki.get!(todo.uuid).status == "in_progress"

    TodoMe.RadixCache.TodoStore.set_status(todo.uuid, nil)

    assert Enum.find(TodoMe.RadixCache.TodoStore.sync().all, &(&1.uuid == todo.uuid)).status ==
             nil

    TodoMe.open(todo.uuid)
    assert TodoMe.RadixCache.ViewStore.sync().selected_uuid == todo.uuid
  end

  defp restore(app, key, nil), do: Application.delete_env(app, key)
  defp restore(app, key, value), do: Application.put_env(app, key, value)
end
