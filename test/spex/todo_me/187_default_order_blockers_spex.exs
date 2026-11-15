defmodule TodoMe.DefaultOrderBlockersSpex do
  @moduledoc """
  Under the Default sort, a TODO comes after the TODOs it waits on, so the
  list reads top to bottom in the order the work can be done; creation order
  still breaks a tie. Another sort ignores the links.

  From QA B-275 piece 5 (INBOX U-011: "we would order them (by default) in
  the order that we need to complete the tasks"). Before it, Default was
  creation order alone, and a waiting TODO stayed above its blocker.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @waiting "Water the plants"
  @blocker "Plan the cobalt expedition"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp titles(todos), do: Enum.map(todos.visible, & &1.title)

  defp index(todos, title), do: Enum.find_index(titles(todos), &(&1 == title))

  defp blocker_uuids(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  spex "Default order follows blocked-by links",
    description: "a waiting TODO is drawn after its blocker under Default, not under A-Z",
    tags: [:links, :list, :sort] do
    scenario "picking a blocker in the pane moves the row below it" do
      given_ "the Default sort, with \"#{@waiting}\" above \"#{@blocker}\"", context do
        AppReset.reset!()
        TodoStore.set_sort(:default)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.sort == :default and index(todos, @waiting) < index(todos, @blocker)
               end),
               "the fixture's Default order changed: #{inspect(titles(AppReset.todos()))}"

        {:ok, context}
      end

      when_ "\"#{@waiting}\" is opened and \"#{@blocker}\" picked in its blocked-by field",
            context do
        assert AppReset.wait_for_text?(@waiting)
        Process.sleep(300)
        AppReset.click_todo!(@waiting)
        waiting = AppReset.todo!(@waiting)

        assert AppReset.wait_for_view(&(&1.selected_uuid == waiting.uuid)),
               "clicking the row did not open #{@waiting}"

        assert AppReset.wait_for_on_screen?([:blocker_pick_field])
        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_field)

        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick)),
               "the press left focus at #{inspect(AppReset.view().focus)}"

        Keyboard.type("cobalt")
        assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "no TODO was listed"
        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_0)
        {:ok, Map.put(context, :waiting, waiting)}
      end

      then_ "the link is stored and \"#{@waiting}\" is drawn after \"#{@blocker}\"",
            context do
        blocker = AppReset.todo!(@blocker)

        assert AppReset.wait_for_todos(
                 &(blocker_uuids(&1, context.waiting.uuid) == [blocker.uuid])
               ),
               "the pick stored no link"

        assert AppReset.wait_for_todos(&(index(&1, @waiting) > index(&1, @blocker))),
               "the waiting TODO stayed above its blocker: #{inspect(titles(AppReset.todos()))}"

        # Only the waiting TODO moved: the rest keep their creation order.
        assert AppReset.todos() |> titles() |> Enum.take(-2) == [@blocker, @waiting]
        {:ok, context}
      end

      when_ "the sort is Title A-Z", context do
        # Setup, not the gesture under test: the Sort box has its own spex (03).
        TodoStore.set_sort(:title_asc)
        {:ok, context}
      end

      then_ "the link no longer orders the rows", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todos.sort == :title_asc and titles(todos) == Enum.sort(titles(todos))
               end),
               "A-Z is not alphabetical: #{inspect(titles(AppReset.todos()))}"

        {:ok, context}
      end
    end
  end
end
