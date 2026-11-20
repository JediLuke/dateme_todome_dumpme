defmodule TodoMe.ShiftHomeEndSelectSpex do
  @moduledoc """
  Shift+Home and Shift+End select to the start and the end of the caret's
  line in every text field, so the next typed character replaces the line.

  QA's F-007 (T-72): in the details editor Shift+Home and Shift+End selected
  nothing and did not move the caret, so `Y` typed after Shift+Home from the
  title's end was appended and saved ("Plan the cobalt expeditionY"), and `Z`
  after Home, Shift+End in the description was spliced in front of it. The
  search bar did the same ("Wcobalt"). Real keys, asserted against storage
  for the editor (a write, D8) and against the store for the search.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @todo "Plan the cobalt expedition"
  @description "a distinctive phrase to search for"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Shift+Home and Shift+End select the line",
    description: "the next typed character replaces what they selected",
    tags: [:details, :editor, :search, :keyboard, :selection] do
    scenario "the details editor: Shift+Home in the title, Shift+End in the description" do
      given_ "the editor is open on a TODO with a one-line description", context do
        AppReset.reset_view!()
        todo = AppReset.todo!(@todo)
        assert todo.data == @description, "the fixture changed: #{inspect(todo.data)}"
        AppReset.click_todo!(@todo)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid)), "the TODO did not open"
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "the editor did not open"
        Process.sleep(400)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "the title takes End, Shift+Home, Y and the description Home, Shift+End, Z",
            context do
        AppReset.focus_field!(:title_editor, {24, 10})
        Keyboard.chord(:key_end)
        Keyboard.chord(:key_home, [:shift])
        Keyboard.type("Y")

        AppReset.focus_field!(:description_editor, {24, 10})
        Keyboard.chord(:key_home)
        Keyboard.chord(:key_end, [:shift])
        Keyboard.type("Z")
        Process.sleep(400)
        Probes.click_element("save_todo")
        {:ok, context}
      end

      then_ "storage holds the title Y and the description Z", context do
        stored = fn -> Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)) end

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && todo.title != @todo
               end),
               "the save never changed the title: #{inspect(stored.().title)}"

        assert stored.().title == "Y",
               "Shift+Home did not select the title: stored #{inspect(stored.().title)}"

        assert stored.().data == "Z",
               "Shift+End did not select the description: stored #{inspect(stored.().data)}"

        AppReset.reset!()
        {:ok, context}
      end
    end

    scenario "the search bar: Home, Shift+End, W" do
      given_ "the search bar holds a query", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_todos(&(&1.search == "cobalt"))
        {:ok, context}
      end

      when_ "Home, Shift+End and W are pressed", context do
        Keyboard.chord(:key_home)
        Keyboard.chord(:key_end, [:shift])
        Keyboard.type("W")
        {:ok, context}
      end

      then_ "the query is W", context do
        assert AppReset.wait_for_todos(&(&1.search == "W")),
               "Shift+End did not select the query: #{inspect(AppReset.todos().search)}"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
