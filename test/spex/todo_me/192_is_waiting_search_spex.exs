defmodule TodoMe.IsWaitingSearchSpex do
  @moduledoc """
  `is:waiting` typed into the search box shows the open TODOs still waiting on
  an open blocker, and nothing else: not a done TODO with an open blocker, not
  one whose only blocker is done, and not the blockers themselves.

  From QA B-275 piece 7 (INBOX U-011: "filters and `status:blocked` stay
  status-only. Add `is:waiting` to the query language for the derived
  state"). Before it the words were searched for as text and matched nothing.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @waiting "Water the plants"
  @blocker "Fix the leaking tap"
  @waits_on_done "Read Widgex guide"
  @done_blocker "Shipped it"
  @done_waiting "Cancelled thing"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "is:waiting",
    description: "the search language finds TODOs waiting on an open blocker",
    tags: [:links, :search] do
    scenario "one open waiter, one waiting on a done TODO, one finished waiter" do
      given_ "\"#{@waiting}\" waits on an open TODO; two others wait but don't count",
             context do
        AppReset.reset!()
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)
        waits_on_done = AppReset.todo!(@waits_on_done)
        done_blocker = AppReset.todo!(@done_blocker)
        done_waiting = AppReset.todo!(@done_waiting)

        assert done_blocker.status == "done" and done_waiting.status == "cancelled",
               "the fixture's statuses changed"

        # Setup, not the gesture under test: the picker has its own spex (182).
        TodoStore.add_blocker(waiting.uuid, blocker.uuid)
        TodoStore.add_blocker(waits_on_done.uuid, done_blocker.uuid)
        TodoStore.add_blocker(done_waiting.uuid, blocker.uuid)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.count(todos.all, &blocked_by?/1) == 3
               end),
               "the links were never stored"

        assert AppReset.wait_for_text?(@waiting)
        Process.sleep(300)
        {:ok, Map.put(context, :waiting, waiting)}
      end

      when_ "the search box is pressed and is:waiting typed", context do
        AppReset.click_element_at!(:search_field)
        assert AppReset.wait_for_view(&(&1.focus == :search)), "the press did not focus search"
        # As spex 177: keys typed at once after the press can be dropped.
        Process.sleep(500)
        Keyboard.type("is:waiting")
        {:ok, context}
      end

      then_ "only the open waiting TODO is listed", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "is:waiting" and
                   Enum.map(todos.visible, & &1.uuid) == [context.waiting.uuid]
               end),
               "#{inspect(AppReset.todos().search)} listed " <>
                 inspect(Enum.map(AppReset.todos().visible, & &1.title))

        {:ok, context}
      end
    end
  end

  defp blocked_by?(%{links: links}) when is_list(links),
    do: Enum.any?(links, &(to_string(&1.kind) == "blocked_by"))

  defp blocked_by?(_todo), do: false
end
