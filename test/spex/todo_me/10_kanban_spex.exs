defmodule TodoMe.KanbanSpex do
  @moduledoc "The board groups by status, and the keyboard moves a TODO between columns."
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.AppReset

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Kanban", description: "five columns over the same collection", tags: [:kanban] do
    scenario "switching to the board" do
      when_ "tab is pressed", context do
        Probes.send_keys("tab", [])
        Process.sleep(800)
        {:ok, context}
      end

      then_ "the view store is in kanban mode and the columns are on screen" do
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        assert AppReset.wait_for_text?("Untriaged")
        assert AppReset.wait_for_text?("In progress")
        assert AppReset.wait_for_text?("Blocked")
        assert AppReset.wait_for_text?("Done")
        assert AppReset.wait_for_text?("Cancelled")

        # The list draws those words too; only the board's headers carry a
        # count (QA B-173).
        for column <- ["Untriaged", "In progress", "Blocked", "Done", "Cancelled"] do
          assert AppReset.wait_for_text_matching?(~r/^#{column}  \d+$/),
                 "no #{column} column header on screen"
        end

        :ok
      end

      then_ "the seeded statuses land in their own columns" do
        board = AppReset.todos().board

        titles = fn key ->
          {_k, _t, items} = Enum.find(board, fn {k, _t, _i} -> k == key end)
          Enum.map(items, & &1.title)
        end

        assert "Water the plants" in titles.(:in_progress)
        assert "Read Widgex guide" in titles.(:blocked)
        assert "Shipped it" in titles.(:done)
        assert "Old idea" in titles.(:untriaged)
        :ok
      end

      # T-98: the board's keys were a status-bar hint; the bar draws none now.
      then_ "the board has the keyboard, and the status bar names no keys" do
        assert AppReset.view().mode == :kanban
        assert AppReset.key_hints() == [], "key hints drawn: #{inspect(AppReset.key_hints())}"
        :ok
      end
    end

    scenario "moving a TODO to the next column" do
      when_ "the cursor is put on an untriaged TODO and > pressed", context do
        todo = AppReset.todo!("Old idea")
        TodoMe.RadixCache.TodoStore.set_cursor(todo.uuid)
        AppReset.todos()
        Probes.send_keys("dot", [:shift])
        Process.sleep(900)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "it has moved a column, in storage and on the board", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && todo.status == "in_progress"
               end)

        assert column_of(AppReset.todos().board, context.uuid) == :in_progress
        {:ok, context}
      end

      when_ "< is pressed", context do
        Probes.send_keys("comma", [:shift])
        Process.sleep(900)
        {:ok, context}
      end

      then_ "it is back where it started", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && is_nil(todo.status)
               end)

        {:ok, context}
      end
    end

    scenario "back to the list" do
      when_ "tab is pressed again", context do
        Probes.send_keys("tab", [])
        Process.sleep(700)
        {:ok, context}
      end

      then_ "the list is showing" do
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        :ok
      end
    end
  end

  defp column_of(board, uuid) do
    Enum.find_value(board, fn {key, _title, items} ->
      if Enum.any?(items, &(&1.uuid == uuid)), do: key
    end)
  end
end
