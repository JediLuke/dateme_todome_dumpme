defmodule TodoMe.CompleteDemotesHighlightSpex do
  @moduledoc """
  Completing the highlighted parent during a search that keeps only open
  TODOs moves the highlight onto the next match, as completing any other row
  does, never leaving it on the parent now drawn only as context.

  From QA B-291 (shift 20261016-182001, P2-09): with "is:open" in the bar and
  the highlight on a parent with an open subtask, space and Just this one
  finished the parent, which the search then drew dimmed above its subtask,
  and the highlight stayed on it. The next space, meant for the next TODO,
  reopened the parent instead.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Plan the cobalt expedition"
  @child "Quilt the beds"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "Completing the highlighted parent during a search",
    description: "the finished parent stays drawn as context; the highlight moves on",
    tags: [:list, :search, :subtasks, :complete] do
    scenario "space, Just this one, then space again under \"is:open\"" do
      given_ "an open subtask under #{@parent}, searched with \"is:open\"", context do
        AppReset.reset!()
        AppReset.reset_view!()
        parent = uuid_of(@parent)
        TodoStore.add_subtask(parent, @child)

        assert AppReset.wait_for_todos(fn snap ->
                 Enum.any?(snap.all, &(&1.title == @child))
               end),
               "the subtask never reached the store"

        AppReset.focus_field!(:search_field)
        Keyboard.type("is:open")
        assert AppReset.wait_for_todos(&(&1.search == "is:open"))
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&(&1.focus == :list))

        TodoStore.set_cursor(parent)
        assert AppReset.wait_for_todos(&(&1.cursor == parent))

        assert titles_from(AppReset.todos(), @parent) == [@parent, @child],
               "the search drew #{inspect(Enum.map(AppReset.todos().visible, & &1.title))}"

        {:ok, Map.merge(context, %{parent: parent, child: uuid_of(@child)})}
      end

      when_ "space is pressed and the confirm answered Just this one", context do
        Process.sleep(300)
        Keyboard.chord(:key_space)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete))
        assert AppReset.wait_for_on_screen?([:confirm_complete_one])
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_one)
        assert AppReset.wait_for_todos(fn _ -> status_of(@parent) == "done" end)
        assert AppReset.wait_for_view(&is_nil(&1.dialog))
        {:ok, context}
      end

      then_ "the parent is drawn as context and the highlight is on its subtask", context do
        todos = AppReset.todos()

        assert titles_from(todos, @parent) == [@parent, @child],
               "after the complete the list drew #{inspect(Enum.map(todos.visible, & &1.title))}"

        on = Enum.find(todos.all, &(&1.uuid == todos.cursor))

        assert on && on.title == @child,
               "the highlight stayed on #{inspect(on && on.title)}, which \"is:open\" no " <>
                 "longer matches: it is drawn only as its subtask's parent"

        {:ok, context}
      end

      when_ "space is pressed again", context do
        Process.sleep(300)
        Keyboard.chord(:key_space)
        {:ok, context}
      end

      then_ "the subtask is done and the parent stays done", context do
        assert AppReset.wait_for_todos(fn _ -> status_of(@child) == "done" end),
               "the second space did not complete #{@child}: it is #{inspect(status_of(@child))}"

        assert status_of(@parent) == "done",
               "the second space reopened #{@parent}"

        {:ok, context}
      end
    end
  end

  defp uuid_of(title), do: Enum.find(AppReset.todos().all, &(&1.title == title)).uuid

  defp status_of(title), do: Enum.find(AppReset.todos().all, &(&1.title == title)).status

  # The drawn titles from `first` on, two of them: the parent and the row below it.
  defp titles_from(todos, first) do
    todos.visible
    |> Enum.map(& &1.title)
    |> Enum.drop_while(&(&1 != first))
    |> Enum.take(2)
  end
end
