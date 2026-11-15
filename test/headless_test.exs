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
      due_date: Date.add(TodoMe.Core.Clock.today(), 10),
      planned_date: TodoMe.Core.Clock.today()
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

  test "metadata setters write through Memelex and can change and clear a value" do
    TodoMe.RadixCache.TodoStore.set_filter(:all)
    TodoMe.RadixCache.TodoStore.set_search("")
    title = "Metadata round trip"
    TodoMe.create(%{title: title, description: "", priority: 5})

    todo = Enum.find(TodoMe.RadixCache.TodoStore.sync().all, &(&1.title == title))
    assert todo
    # Creation is a single write: priority and body land with the record.
    assert TodoMe.Core.Query.int_priority(todo) == 5

    store = TodoMe.RadixCache.TodoStore

    store.set_priority(todo.uuid, 1)
    store.set_due_date(todo.uuid, ~D[2026-09-01])
    # Changing an existing due date is the case Memelex's own setter raises on.
    store.set_due_date(todo.uuid, ~D[2026-10-05])
    store.set_status(todo.uuid, "in_progress")
    reloaded = Enum.find(store.sync().all, &(&1.uuid == todo.uuid))

    assert TodoMe.Core.Query.int_priority(reloaded) == 1
    assert TodoMe.Core.Dates.due_date(reloaded) |> TodoMe.Core.Dates.to_date() == ~D[2026-10-05]
    assert reloaded.status == "in_progress"

    # The producer half of the constellation's loose date system: a date write
    # also applies the ISO tag, so `Memelex.My.Calendar`'s tag-reading API —
    # and any other consumer of the tag spelling — sees this record too.
    assert "2026-10-05" in reloaded.tags
    assert Memelex.My.Wiki.get!(todo.uuid).status == "in_progress"

    store.set_due_date(todo.uuid, nil)
    store.set_priority(todo.uuid, nil)
    store.set_status(todo.uuid, nil)
    cleared = Enum.find(store.sync().all, &(&1.uuid == todo.uuid))

    assert TodoMe.Core.Dates.due_date(cleared) == nil
    assert TodoMe.Core.Query.int_priority(cleared) == nil
    assert cleared.status == nil
  end

  # QA B-047 (Q-010): changing or clearing a date untags the old ISO day,
  # unless the TODO's other date is still on it.
  test "changing or clearing a date takes its old ISO tag with it" do
    store = TodoMe.RadixCache.TodoStore
    store.set_filter(:all)
    store.set_search("")
    title = "Date tag round trip"
    TodoMe.create(%{title: title, tags: ["errands"]})
    todo = Enum.find(store.sync().all, &(&1.title == title))
    assert todo

    date_tags = fn ->
      reloaded = Enum.find(store.sync().all, &(&1.uuid == todo.uuid))
      reloaded.tags |> Enum.filter(&(&1 =~ ~r/^\d{4}-\d{2}-\d{2}$/)) |> Enum.sort()
    end

    store.set_planned_date(todo.uuid, ~D[2026-10-20])
    store.set_planned_date(todo.uuid, ~D[2026-10-25])
    assert date_tags.() == ["2026-10-25"]

    # Due on the planned day: clearing Due must leave Planned's tag.
    store.set_due_date(todo.uuid, ~D[2026-10-25])
    store.set_due_date(todo.uuid, nil)
    assert date_tags.() == ["2026-10-25"]

    store.set_planned_date(todo.uuid, nil)
    assert date_tags.() == []

    reloaded = Enum.find(store.sync().all, &(&1.uuid == todo.uuid))
    assert "errands" in reloaded.tags
    assert "#TODO" in reloaded.tags
    assert Memelex.My.Wiki.get!(todo.uuid).tags == reloaded.tags
  end

  # QA B-068: the details editor's Save replaces its chip set in one write;
  # `#TODO` is the machine's and survives it. Since Q-028 the chips include
  # every ISO day, so the editor sends a day it keeps and drops one it lost.
  test "update_todo replaces the user's tags and keeps the system tags" do
    store = TodoMe.RadixCache.TodoStore
    store.set_filter(:all)
    store.set_search("")
    title = "Tag replace round trip"

    TodoMe.create(%{title: title, tags: ["errands", "home"], due_date: ~D[2026-10-20]})
    todo = Enum.find(store.sync().all, &(&1.title == title))
    assert todo
    assert "2026-10-20" in todo.tags

    store.update_todo(todo.uuid, %{tags: [" work ", "home", "work", "", "2026-10-20"]})
    reloaded = Enum.find(store.sync().all, &(&1.uuid == todo.uuid))

    # Storage owns the order; the set is what was saved.
    assert Enum.sort(TodoMe.Core.Tags.user_tags(reloaded.tags)) == ["home", "work"]
    assert "#TODO" in reloaded.tags
    assert "2026-10-20" in reloaded.tags
    assert Memelex.My.Wiki.get!(todo.uuid).tags == reloaded.tags

    # An edit that leaves the tags out never touches them.
    store.update_todo(todo.uuid, %{title: "Tag replace, renamed"})
    renamed = Enum.find(store.sync().all, &(&1.uuid == todo.uuid))
    assert renamed.tags == reloaded.tags

    # Removing the Due day's chip removes the tag but leaves Due alone (the
    # user's answer to Q-028).
    store.update_todo(todo.uuid, %{tags: []})
    cleared = Enum.find(store.sync().all, &(&1.uuid == todo.uuid))
    assert TodoMe.Core.Tags.user_tags(cleared.tags) == []
    assert "#TODO" in cleared.tags
    refute "2026-10-20" in cleared.tags
    assert TodoMe.Core.Dates.due_date(cleared) |> TodoMe.Core.Dates.to_date() == ~D[2026-10-20]
  end

  test "a write failure surfaces as last_error instead of crashing the store" do
    store = TodoMe.RadixCache.TodoStore
    pid = Process.whereis(store)

    store.update_todo("no-such-uuid", %{title: "nope"})
    snapshot = store.sync()

    assert is_binary(snapshot.last_error)
    assert Process.whereis(store) == pid, "the store must survive a failed write"

    # A subsequent successful write clears the error.
    store.set_filter(:all)
    TodoMe.create(%{title: "after failure"})
    assert store.sync().last_error == nil
  end

  # The details editor closes on its own Save's answer, so the answer must
  # name that Save, and a refused one must say so (QA B-436).
  test "update_todo/3 answers in last_write with its ref, landed or refused" do
    store = TodoMe.RadixCache.TodoStore
    store.set_filter(:all)
    TodoMe.create(%{title: "Acked write"})
    todo = Enum.find(store.sync().all, &(&1.title == "Acked write"))

    ok = make_ref()
    store.update_todo(todo.uuid, %{title: "Acked write, renamed"}, ok)
    assert store.sync().last_write == {ok, :ok}

    # The same edit again changes no data, and is still answered.
    again = make_ref()
    store.update_todo(todo.uuid, %{title: "Acked write, renamed"}, again)
    assert store.sync().last_write == {again, :ok}

    refused = make_ref()
    store.update_todo("no-such-uuid", %{title: "nope"}, refused)
    snapshot = store.sync()
    assert snapshot.last_write == {refused, :error}
    assert is_binary(snapshot.last_error)
  end

  defp restore(app, key, nil), do: Application.delete_env(app, key)
  defp restore(app, key, value), do: Application.put_env(app, key, value)
end
