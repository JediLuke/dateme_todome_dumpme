defmodule TodoMe.DoubleClickBlockerCrossSpex do
  @moduledoc """
  A double-click on a blocker's × in the details pane removes that one link,
  as a click does.

  From QA B-323 (shift 20261017-050001, P2-03 pass 2): the first press
  removed the link and redrew the "Blocked by" line, the next blocker's ×
  slid left under the pointer, and the second press removed that one too.
  Same family as B-155/B-223 (a double-click's second press lands on what
  the first moved there).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @waiting "Water the plants"
  # Titles of one length (the font is monospaced), so once the first link
  # goes the second × is drawn exactly where the first one was.
  @first "Read Widgex guide"
  @second "Write TodoMe spex"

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

  spex "A double-click on a blocker's × removes one link",
    description: "the second press does not remove the blocker that slid under it",
    tags: [:links, :details, :double_click] do
    scenario "a TODO blocked by two TODOs, its first × double-clicked" do
      given_ "\"#{@waiting}\" blocked by \"#{@first}\" and \"#{@second}\", open in the pane",
             context do
        AppReset.reset!()
        waiting = AppReset.todo!(@waiting)
        first = AppReset.todo!(@first)
        second = AppReset.todo!(@second)

        # Setup, not the gesture under test (the picker has spex 182).
        TodoStore.add_blocker(waiting.uuid, first.uuid)

        assert AppReset.wait_for_todos(&(blocker_uuids(&1, waiting.uuid) == [first.uuid])),
               "the first link was never stored"

        TodoStore.add_blocker(waiting.uuid, second.uuid)

        assert AppReset.wait_for_todos(
                 &(blocker_uuids(&1, waiting.uuid) == [first.uuid, second.uuid])
               ),
               "the second link was never stored"

        assert AppReset.wait_for_text?(@waiting)
        Process.sleep(300)
        AppReset.click_todo!(@waiting)

        assert AppReset.wait_for_view(&(&1.selected_uuid == waiting.uuid)),
               "clicking the row did not open it"

        assert AppReset.wait_for_text_matching?(~r/^Blocked by$/), "no \"Blocked by\" line"
        Process.sleep(400)
        {:ok, Map.merge(context, %{waiting: waiting, first: first, second: second})}
      end

      when_ "the first blocker's × is double-clicked", context do
        {x, y} = AppReset.click_element_at!(inspect({:blocker_remove, context.first.uuid}))
        Process.sleep(60)
        Probes.click(x, y)
        Process.sleep(900)
        {:ok, context}
      end

      then_ "only that link went; the second blocker still holds it", context do
        assert AppReset.wait_for_todos(
                 &(blocker_uuids(&1, context.waiting.uuid) == [context.second.uuid])
               ),
               "links now: #{inspect(blocker_uuids(AppReset.todos(), context.waiting.uuid))}"

        # And it stays that way: the second press is not merely late.
        Process.sleep(600)

        assert blocker_uuids(AppReset.todos(), context.waiting.uuid) == [context.second.uuid],
               "the second press removed \"#{@second}\" too"

        assert AppReset.view().selected_uuid == context.waiting.uuid,
               "the second press opened another TODO"

        {:ok, context}
      end
    end
  end
end
