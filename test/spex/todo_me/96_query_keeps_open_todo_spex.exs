defmodule TodoMe.QueryKeepsOpenTodoSpex do
  @moduledoc """
  While the details pane is open, a search or filter that hides its TODO
  leaves the cursor on that TODO: no row is highlighted, Enter reopens what
  is already on screen, and `j` steps onto the first row shown.

  From QA Q-027 (shift 20261014-033001): with the pane on "Fix the leaking
  tap", typing `water` into search moved the list's cursor to "Water the
  plants" and drew it highlighted while the pane still showed the tap, and
  Enter opened the highlighted one. The user's answer: option 1, "the pane
  and the cursor are one 'current' TODO".
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    Process.sleep(1_500)
    :ok
  end

  spex "a query keeps the open TODO current",
    description: "searching or filtering the open TODO away leaves the cursor on it",
    tags: [:list, :details, :search, :filter] do
    scenario "a search that hides the open TODO" do
      when_ "a row is clicked open and a search typed that hides it", context do
        tap = open!("Fix the leaking tap")
        AppReset.focus_field!(:search_field)
        Keyboard.type("water")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "water" end)
        {:ok, Map.put(context, :tap, tap.uuid)}
      end

      then_ "the pane and the cursor both stay on the hidden TODO", context do
        todos = AppReset.todos()
        assert Enum.map(todos.visible, & &1.title) == ["Water the plants"]
        assert todos.cursor == context.tap
        assert AppReset.view().selected_uuid == context.tap
        {:ok, context}
      end

      when_ "Esc gives the list the keyboard and Enter is pressed", context do
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> view.focus == :list end)
        Keyboard.chord(:key_enter)
        Process.sleep(600)
        {:ok, context}
      end

      then_ "Enter reopens what is on screen", context do
        assert AppReset.view().selected_uuid == context.tap
        assert AppReset.todos().cursor == context.tap
        {:ok, context}
      end

      when_ "j is pressed", context do
        Keyboard.type("j")
        {:ok, context}
      end

      then_ "the cursor steps onto the first row shown, and the pane follows", context do
        water = AppReset.todo!("Water the plants").uuid
        assert AppReset.wait_for_todos(fn todos -> todos.cursor == water end)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == water end)
        {:ok, context}
      end
    end

    scenario "a filter preset that hides the open TODO, then one that shows it" do
      when_ "a row is clicked open and the Done filter chosen", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(1_000)
        tap = open!("Fix the leaking tap")
        # Done is the 13th entry in the filter menu.
        AppReset.choose_option!(:filter_select, 12)
        assert AppReset.wait_for_todos(fn todos -> todos.search == "status:done" end)
        {:ok, Map.put(context, :tap, tap.uuid)}
      end

      then_ "the cursor stays on the open TODO, which no row shows", context do
        todos = AppReset.todos()
        refute Enum.any?(todos.visible, &(&1.uuid == context.tap))
        assert todos.visible != []
        assert todos.cursor == context.tap
        assert AppReset.view().selected_uuid == context.tap
        {:ok, context}
      end

      when_ "All is chosen", context do
        Process.sleep(600)
        AppReset.choose_option!(:filter_select, 1)
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        {:ok, context}
      end

      then_ "the open TODO is back in the list with the cursor on it", context do
        todos = AppReset.todos()
        assert Enum.any?(todos.visible, &(&1.uuid == context.tap))
        assert todos.cursor == context.tap
        {:ok, context}
      end
    end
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
