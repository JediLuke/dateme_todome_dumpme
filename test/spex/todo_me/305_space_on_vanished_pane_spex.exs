defmodule TodoMe.SpaceOnVanishedPaneSpex do
  @moduledoc """
  While the details pane says "This TODO is no longer here", no list row is
  highlighted and space completes nothing; `j` steps onto a row and opens it.

  From QA B-422 (shift 20261018-194001): once another client deleted the
  open TODO, the list highlighted the row that slid into its place while
  the pane still said it was gone, and space completed that row, a TODO the
  pane never showed. Q-027's answer: the pane and the cursor are one
  "current" TODO.
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @gone "Write TodoMe spex"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp statuses(snap), do: Map.new(snap.all, &{&1.uuid, &1.status})
  defp highlighted?(snap), do: Enum.any?(snap.visible, &(&1.uuid == snap.cursor))

  spex "Space on a pane whose TODO another client deleted",
    description: "highlights no row and completes nothing",
    tags: [:complete, :memex, :keyboard, :cursor] do
    scenario "space, then j, after the open TODO was deleted elsewhere" do
      given_ "\"#{@gone}\" open, then deleted by another client", context do
        AppReset.reset!()
        uuid = AppReset.todo!(@gone).uuid
        AppReset.click_todo!(@gone)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        assert AppReset.wait_for_todos(&(&1.cursor == uuid))
        # Setup, not the gesture under test: another client's delete.
        MemexSeeder.delete_prefixed_as_another_client!(@gone)
        assert AppReset.wait_for_todos(&(not Enum.any?(&1.all, fn t -> t.uuid == uuid end)))
        assert AppReset.wait_for_text?("This TODO is no longer here")
        {:ok, Map.put(context, :gone, uuid)}
      end

      then_ "no row is highlighted", context do
        Process.sleep(300)
        snap = TodoStore.sync()

        # The message is built only on failure: `refute`'s is eager.
        if row = Enum.find(snap.visible, &(&1.uuid == snap.cursor)) do
          flunk("the list highlights #{inspect(row.title)} while the pane says its TODO is gone")
        end

        {:ok, Map.put(context, :before, statuses(snap))}
      end

      when_ "space is pressed", context do
        Keyboard.type(" ")
        {:ok, context}
      end

      then_ "no TODO's status changes", context do
        if AppReset.wait_for_todos(&(statuses(&1) != context.before), 1_000) do
          snap = TodoStore.sync()

          changed =
            for %{uuid: uuid, status: status} = todo <- snap.all,
                status != context.before[uuid],
                do: {todo.title, status}

          flunk("space changed #{inspect(changed)}")
        end

        {:ok, context}
      end

      when_ "j is pressed", context do
        Keyboard.type("j")
        {:ok, context}
      end

      then_ "a drawn row is highlighted and the pane opens it", context do
        assert AppReset.wait_for_todos(&highlighted?/1),
               "j left no row highlighted (cursor #{inspect(TodoStore.sync().cursor)})"

        cursor = TodoStore.sync().cursor

        assert AppReset.wait_for_view(&(&1.selected_uuid == cursor)),
               "the pane shows #{inspect(ViewStore.sync().selected_uuid)}, " <>
                 "the highlight #{inspect(cursor)}"

        assert cursor != context.gone
        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
