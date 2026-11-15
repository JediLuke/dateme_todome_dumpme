defmodule TodoMe.SearchCursorOnMatchSpex do
  @moduledoc """
  A search that hides the highlighted TODO puts the highlight on a match,
  never on a parent drawn only as context for one.

  From QA B-249 (shift 20261015-221001, C-09 pass 2): with the highlight on
  Bulk row 001, typing "child" left it on "Bulk row 040", a dimmed parent
  drawn only for its matching subtask. The status line said "4 matching";
  Enter, Enter opened a TODO the search did not match.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "A search lands the highlight on a match",
    description: "the next surviving row after the old highlight may be a dimmed parent",
    tags: [:list, :search, :subtasks] do
    scenario "the parent of the only match sits between the highlight and the match" do
      given_ "a subtask under Plan the cobalt expedition, the highlight on Fix the leaking tap",
             context do
        AppReset.reset!()
        AppReset.reset_view!()
        plan = uuid_of("Plan the cobalt expedition")
        TodoStore.add_subtask(plan, "Quilt the beds")

        assert AppReset.wait_for_todos(fn snap ->
                 Enum.any?(snap.visible, &(&1.title == "Quilt the beds"))
               end),
               "the subtask never reached the list"

        tap = uuid_of("Fix the leaking tap")
        TodoStore.set_cursor(tap)
        assert AppReset.wait_for_todos(&(&1.cursor == tap))
        {:ok, Map.put(context, :plan, plan)}
      end

      when_ "the search bar is given \"quilt\"", context do
        AppReset.focus_field!(:search_field)
        Keyboard.type("quilt")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "quilt" end)
        {:ok, context}
      end

      then_ "the highlight is on the subtask, not its dimmed parent (QA B-249)", context do
        todos = AppReset.todos()

        assert Enum.map(todos.visible, & &1.title) ==
                 ["Plan the cobalt expedition", "Quilt the beds"],
               "the search drew #{inspect(Enum.map(todos.visible, & &1.title))}"

        on = Enum.find(todos.all, &(&1.uuid == todos.cursor))

        assert on && on.title == "Quilt the beds",
               "the highlight went to #{inspect(on && on.title)}, a row the search " <>
                 "does not match, drawn only as the match's parent"

        {:ok, context}
      end
    end

    scenario "the highlight is on the parent the search turns into context" do
      given_ "a subtask under Plan the cobalt expedition, the highlight on that parent",
             context do
        AppReset.reset!()
        AppReset.reset_view!()
        plan = uuid_of("Plan the cobalt expedition")
        TodoStore.add_subtask(plan, "Quilt the beds")

        assert AppReset.wait_for_todos(fn snap ->
                 Enum.any?(snap.visible, &(&1.title == "Quilt the beds"))
               end),
               "the subtask never reached the list"

        TodoStore.set_cursor(plan)
        assert AppReset.wait_for_todos(&(&1.cursor == plan))
        {:ok, Map.put(context, :plan, plan)}
      end

      when_ "the search bar is given \"quilt\"", context do
        AppReset.focus_field!(:search_field)
        Keyboard.type("quilt")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "quilt" end)
        {:ok, context}
      end

      then_ "the highlight moves to the match, off the now-dimmed parent (QA B-286)", context do
        todos = AppReset.todos()

        assert Enum.map(todos.visible, & &1.title) ==
                 ["Plan the cobalt expedition", "Quilt the beds"],
               "the search drew #{inspect(Enum.map(todos.visible, & &1.title))}"

        on = Enum.find(todos.all, &(&1.uuid == todos.cursor))

        assert on && on.title == "Quilt the beds",
               "the highlight stayed on #{inspect(on && on.title)}, which the search " <>
                 "does not match: it is drawn only as the match's parent"

        {:ok, context}
      end
    end
  end

  defp uuid_of(title), do: Enum.find(AppReset.todos().all, &(&1.title == title)).uuid
end
