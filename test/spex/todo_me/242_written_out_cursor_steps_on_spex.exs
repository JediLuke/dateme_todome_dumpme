defmodule TodoMe.WrittenOutCursorStepsOnSpex do
  @moduledoc """
  When a write takes the open TODO out of the list (Complete under
  "Active"), the cursor stays on it (Q-027), and `j`/`k` then step on from
  the place it had: `j` to the row that took its place, `k` to the row
  above.

  From QA B-355 (shift 20261017-165001): with 306 rows under "Active",
  completing "Bulk row 099" in the pane, closing the pane and pressing `j`
  threw the cursor, and the list's scroll, back to row 1.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    Process.sleep(1_500)
    :ok
  end

  spex "a cursor a write hid steps on from its place",
    description: "Complete under Active, close the pane, then j or k",
    tags: [:list, :details, :cursor, :filter] do
    scenario "j after completing a middle row in the pane" do
      when_ "Active is chosen and \"Write TodoMe spex\" completed in its pane", context do
        AppReset.reset!()
        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        assert AppReset.wait_for_todos(fn todos -> todos.sort == :default end)
        Process.sleep(1_000)
        # Active is the 3rd entry in the filter menu.
        AppReset.choose_option!(:filter_select, 2)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.filter == :active or todos.search == "is:open"
               end)

        write = open!("Write TodoMe spex")
        AppReset.click_element_at!(:complete_todo)

        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.visible, &(&1.uuid == write.uuid))
               end)

        AppReset.click_element_at!(:close_details)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end)
        {:ok, Map.put(context, :write, write.uuid)}
      end

      then_ "the completed TODO left the list and the cursor stayed on it", context do
        todos = AppReset.todos()
        refute Enum.any?(todos.visible, &(&1.uuid == context.write))
        assert todos.cursor == context.write
        {:ok, context}
      end

      when_ "j is pressed", context do
        Keyboard.type("j")
        {:ok, context}
      end

      then_ "the cursor lands on the row that took its place, not on row 1", context do
        read = AppReset.todo!("Read Widgex guide").uuid
        assert AppReset.wait_for_todos(fn todos -> todos.cursor != context.write end)
        cursor = AppReset.todos().cursor
        title = Enum.find(AppReset.todos().all, &(&1.uuid == cursor)).title
        assert cursor == read, "j went to #{inspect(title)}"
        {:ok, context}
      end
    end

    scenario "k after completing a middle row in the pane" do
      when_ "Active is chosen, \"Write TodoMe spex\" completed and the pane closed", context do
        AppReset.reset!()
        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        assert AppReset.wait_for_todos(fn todos -> todos.sort == :default end)
        Process.sleep(1_000)
        AppReset.choose_option!(:filter_select, 2)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.filter == :active or todos.search == "is:open"
               end)

        write = open!("Write TodoMe spex")
        AppReset.click_element_at!(:complete_todo)

        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.visible, &(&1.uuid == write.uuid))
               end)

        AppReset.click_element_at!(:close_details)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end)
        {:ok, Map.put(context, :write, write.uuid)}
      end

      when_ "k is pressed", context do
        Keyboard.type("k")
        {:ok, context}
      end

      then_ "the cursor lands on the row above its place", context do
        tap = AppReset.todo!("Fix the leaking tap").uuid
        assert AppReset.wait_for_todos(fn todos -> todos.cursor != context.write end)
        cursor = AppReset.todos().cursor
        title = Enum.find(AppReset.todos().all, &(&1.uuid == cursor)).title
        assert cursor == tap, "k went to #{inspect(title)}"
        {:ok, context}
      end
    end

    scenario "a checkbox on another row after completing one in the pane" do
      when_ "\"Write TodoMe spex\" is completed in its pane, the pane closed, and \"Old idea\" ticked",
            context do
        write = complete_and_close!("Write TodoMe spex")
        old_idea = AppReset.todo!("Old idea").uuid
        place = Enum.find_index(AppReset.todos().visible, &(&1.uuid == old_idea))
        AppReset.click_checkbox!("Old idea")

        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.visible, &(&1.uuid == old_idea))
               end)

        {:ok, Map.merge(context, %{write: write, place: place})}
      end

      # Since T-52 (QA F-001) a tick takes the cursor to the ticked row, so
      # "Old idea", ticked out of the list, is the hidden cursor that steps
      # on: to the row that took its place under the pointer. Before T-52
      # the cursor stayed on "Write TodoMe spex" and stepped on from there.
      then_ "the cursor lands on the row that took the ticked row's place, not on row 1",
            context do
        todos = AppReset.todos()
        visible = todos.visible
        expected = Enum.at(visible, min(context.place, length(visible) - 1)).uuid
        title = Enum.find(todos.all, &(&1.uuid == todos.cursor)).title
        assert todos.cursor == expected, "the tick sent the cursor to #{inspect(title)}"
        refute todos.cursor == hd(visible).uuid, "the tick sent the cursor to row 1"
        {:ok, context}
      end
    end
  end

  defp complete_and_close!(title) do
    AppReset.reset!()
    AppReset.reset_view!()
    TodoStore.set_sort(:default)
    assert AppReset.wait_for_todos(fn todos -> todos.sort == :default end)
    Process.sleep(1_000)
    AppReset.choose_option!(:filter_select, 2)
    assert AppReset.wait_for_todos(fn todos -> todos.search == "is:open" end)
    todo = open!(title)
    AppReset.click_element_at!(:complete_todo)

    assert AppReset.wait_for_todos(fn todos ->
             not Enum.any?(todos.visible, &(&1.uuid == todo.uuid))
           end)

    AppReset.click_element_at!(:close_details)
    assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end)
    todo.uuid
  end

  defp open!(title) do
    assert AppReset.wait_for_text?(title)
    AppReset.click_todo!(title)
    todo = AppReset.todo!(title)
    assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
    assert AppReset.wait_for_todos(fn todos -> todos.cursor == todo.uuid end)
    Process.sleep(400)
    todo
  end
end
