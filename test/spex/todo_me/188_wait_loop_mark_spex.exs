defmodule TodoMe.WaitLoopMarkSpex do
  @moduledoc """
  A loop of "blocked by" links that reached the memex from another client
  is broken at its oldest member to order the list under Default, and that
  row says so with "↻ loop" after its "waiting on N". Removing a link of the
  loop in the details pane takes the mark away.

  From QA B-275 piece 5b (INBOX U-011: "A loop arriving from another memex
  client is broken at its oldest member for ordering, and drawn with a ↻
  marker"). Before it, the row gave no sign that its waits were ignored.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  # The older of the two, so the loop is broken at it.
  @older "Water the plants"
  @newer "Plan the cobalt expedition"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp marked(todos), do: for(%{wait_loop?: true} = row <- todos.rows, do: row.uuid)

  defp blocker_uuids(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  spex "A stored loop of waits is marked ↻",
    description: "the TODO a loop was broken at reads ↻ loop until a link of it goes",
    tags: [:links, :list, :sort] do
    scenario "another client closes a loop; the pane's × opens it again" do
      given_ "the Default sort, and \"#{@older}\" and \"#{@newer}\" waiting on each other",
             context do
        AppReset.reset!()
        TodoStore.set_sort(:default)
        older = AppReset.todo!(@older)
        newer = AppReset.todo!(@newer)

        # With no links, Default is creation order.
        assert AppReset.wait_for_todos(fn todos ->
                 titles = Enum.map(todos.visible, & &1.title)

                 todos.sort == :default and
                   Enum.find_index(titles, &(&1 == @older)) <
                     Enum.find_index(titles, &(&1 == @newer))
               end),
               "the fixture's #{@older} is no longer the older TODO"

        MemexSeeder.add_blocker_as_another_client!(@older, @newer)
        MemexSeeder.add_blocker_as_another_client!(@newer, @older)

        {:ok, Map.merge(context, %{older: older, newer: newer})}
      end

      then_ "the older TODO's row is the one marked, on screen as well", context do
        assert AppReset.wait_for_todos(&(marked(&1) == [context.older.uuid])),
               "marked rows: #{inspect(marked(AppReset.todos()))}"

        assert AppReset.wait_for_text_matching?(~r/^waiting on 1  ↻ loop$/),
               "no \"waiting on 1  ↻ loop\" on screen"

        {:ok, context}
      end

      when_ "\"#{@older}\" is opened and its \"#{@newer}\" link's × pressed", context do
        assert AppReset.wait_for_text?(@older)
        Process.sleep(300)
        AppReset.click_todo!(@older)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.older.uuid)),
               "clicking the row did not open it"

        assert AppReset.wait_for_text_matching?(~r/^Blocked by$/), "no \"Blocked by\" line"
        Process.sleep(300)
        AppReset.click_element_at!(inspect({:blocker_remove, context.newer.uuid}))
        {:ok, context}
      end

      then_ "only that link went, and no row is marked any more", context do
        assert AppReset.wait_for_todos(&(blocker_uuids(&1, context.older.uuid) == [])),
               "links now: #{inspect(blocker_uuids(AppReset.todos(), context.older.uuid))}"

        assert blocker_uuids(AppReset.todos(), context.newer.uuid) == [context.older.uuid],
               "the other half of the loop was touched"

        assert AppReset.wait_for_todos(&(marked(&1) == [])),
               "still marked: #{inspect(marked(AppReset.todos()))}"

        assert AppReset.wait_for_no_text_outside_history?("↻ loop"), "\"↻ loop\" is still drawn"
        {:ok, context}
      end
    end
  end
end
