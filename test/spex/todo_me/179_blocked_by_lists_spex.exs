defmodule TodoMe.BlockedByListsSpex do
  @moduledoc """
  A TODO's details pane names the TODOs it waits on on a "Blocked by" line,
  each with a × that removes only that link, and a deleted blocker as
  "(deleted TODO)". A blocker's pane names what it holds up on a "Blocks"
  line. A press on any name opens that TODO.

  From QA B-275 piece 3a (INBOX U-011): before it, a `blocked_by` link could
  be stored but nothing on screen said so.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @waiting "Write TodoMe spex"
  @blocker "Fix the leaking tap"
  @gone "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp blocker_uuids(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  defp ids do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})
    Enum.map(elements, &(Map.get(&1, "raw_id") || Map.get(&1, :raw_id)))
  end

  defp wait_for_id?(id, tries \\ 30) do
    cond do
      id in ids() -> true
      tries == 0 -> false
      true -> Process.sleep(100) && wait_for_id?(id, tries - 1)
    end
  end

  spex "Blocked by and Blocks",
    description: "the pane lists a TODO's blockers and what it blocks, by mouse",
    tags: [:links, :details] do
    scenario "a TODO waits on one live and one deleted TODO" do
      given_ "\"#{@waiting}\" blocked by \"#{@blocker}\" and by \"#{@gone}\", then deleted",
             context do
        AppReset.reset!()
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)
        gone = AppReset.todo!(@gone)

        # Setup, not the gesture under test: the picker is piece 3b.
        TodoStore.add_blocker(waiting.uuid, blocker.uuid)

        assert AppReset.wait_for_todos(&(blocker_uuids(&1, waiting.uuid) == [blocker.uuid])),
               "the first link was never stored"

        TodoStore.add_blocker(waiting.uuid, gone.uuid)
        TodoStore.delete_todo(gone.uuid)

        assert AppReset.wait_for_todos(fn todos ->
                 blocker_uuids(todos, waiting.uuid) == [blocker.uuid, gone.uuid] and
                   not Enum.any?(todos.visible, &(&1.uuid == gone.uuid))
               end),
               "the second link was never stored, or #{@gone} never deleted"

        {:ok, Map.merge(context, %{waiting: waiting, blocker: blocker, gone: gone})}
      end

      when_ "the waiting TODO is opened by its row", context do
        assert AppReset.wait_for_text?(@waiting)
        Process.sleep(300)
        AppReset.click_todo!(@waiting)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.waiting.uuid)),
               "clicking the row did not open it"

        {:ok, context}
      end

      then_ "the pane says Blocked by, names the blocker, and shows the deleted one", context do
        # The label alone: History's "Blocked by: + …" lines don't count.
        assert AppReset.wait_for_text_matching?(~r/^Blocked by$/), "no \"Blocked by\" line"
        assert AppReset.wait_for_text?("(deleted TODO)"), "the deleted blocker is not shown"

        ids = ids()

        for id <- [
              {:blocker_open, context.blocker.uuid},
              {:blocker_remove, context.blocker.uuid},
              {:blocker_remove, context.gone.uuid}
            ] do
          assert inspect(id) in ids, "#{inspect(id)} has no pressable area"
        end

        refute inspect({:blocker_open, context.gone.uuid}) in ids,
               "a deleted blocker should not open"

        {:ok, context}
      end

      when_ "the deleted blocker's × is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(inspect({:blocker_remove, context.gone.uuid}))
        {:ok, context}
      end

      then_ "only that link goes; the live blocker's stays", context do
        assert AppReset.wait_for_todos(
                 &(blocker_uuids(&1, context.waiting.uuid) == [context.blocker.uuid])
               ),
               "links now: #{inspect(blocker_uuids(AppReset.todos(), context.waiting.uuid))}"

        assert AppReset.wait_for_no_text_outside_history?("(deleted TODO)"),
               "the removed link is still drawn"

        {:ok, context}
      end

      when_ "the blocker's name is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(inspect({:blocker_open, context.blocker.uuid}))
        {:ok, context}
      end

      then_ "the blocker is open, and its pane says what it Blocks", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.blocker.uuid)),
               "pressing the name left #{inspect(AppReset.view().selected_uuid)} open"

        assert AppReset.wait_for_text_matching?(~r/^Blocks$/), "no \"Blocks\" line"

        assert wait_for_id?(inspect({:blocks_open, context.waiting.uuid})),
               "#{@waiting} has no pressable area on the Blocks line"

        {:ok, context}
      end

      when_ "the waiting TODO's name on the Blocks line is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(inspect({:blocks_open, context.waiting.uuid}))
        {:ok, context}
      end

      then_ "the waiting TODO is open again, with the list cursor on it", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.waiting.uuid)),
               "pressing the name left #{inspect(AppReset.view().selected_uuid)} open"

        assert AppReset.wait_for_todos(&(&1.cursor == context.waiting.uuid)),
               "the list cursor did not follow"

        {:ok, context}
      end
    end
  end
end
