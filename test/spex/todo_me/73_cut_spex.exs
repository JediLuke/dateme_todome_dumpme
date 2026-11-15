defmodule TodoMe.CutSpex do
  @moduledoc """
  Ctrl+X takes the selection out of a text field, and what is saved is what
  is left.

  From QA B-114 (shift 20261014-055001): a cut reports only the text it took
  (`{:clipboard_cut, id, text}`), never a `:text_changed`, so every draft
  kept the cut text. A New TODO title cut to nothing still created the old
  title; a cut search kept filtering the list.

  The cut goes to the clipboard of whatever display the spex run on;
  whatever was on it before is put back afterwards.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    clipboard = ScenicWidgets.Clipboard.adapter()
    previous = clipboard.paste()

    on_exit(fn ->
      case previous do
        {:ok, text} -> clipboard.copy(text)
        _nothing -> :ok
      end
    end)

    :ok
  end

  defp select_all_and_cut do
    Keyboard.chord(:key_a, [:ctrl])
    Process.sleep(100)
    Keyboard.chord(:key_x, [:ctrl])
    Process.sleep(300)
  end

  spex "Cut",
    description: "Ctrl+X leaves the draft holding what the field shows",
    tags: [:clipboard] do
    scenario "a description cut out of the New TODO dialog" do
      given_ "the dialog open with a title and a description typed", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        Keyboard.type("Cut from the description")
        Keyboard.chord(:key_tab)
        Process.sleep(200)
        Keyboard.type("this goes")
        {:ok, context}
      end

      when_ "Ctrl+A and Ctrl+X in the description, then Create", context do
        select_all_and_cut()
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the TODO is stored with no description", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Cut from the description"))
               end)

        todo = Enum.find(AppReset.todos().all, &(&1.title == "Cut from the description"))
        assert todo.data in [nil, ""], "the description is #{inspect(todo.data)}"
        {:ok, context}
      end
    end

    scenario "a search cut out of the search bar" do
      given_ "a search typed into the bar", context do
        AppReset.reset_view!()
        TodoStore.set_search("")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        Keyboard.type("/")
        assert AppReset.wait_for_view(fn view -> view.focus == :search end)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "cobalt" end)
        {:ok, context}
      end

      when_ "Ctrl+A and Ctrl+X in the bar", context do
        select_all_and_cut()
        {:ok, context}
      end

      then_ "the search is empty and every TODO is back", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end),
               "the search is #{inspect(AppReset.todos().search)}"

        assert length(AppReset.todos().visible) == length(AppReset.todos().all)
        {:ok, context}
      end
    end

    scenario "a description cut out in the details editor" do
      given_ "a TODO open in the editor, the description focused", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Read Widgex guide")
        AppReset.click_todo!(todo.title)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        Keyboard.chord(:key_tab)
        Process.sleep(200)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "Ctrl+A and Ctrl+X in the description, then Ctrl+S", context do
        select_all_and_cut()
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "storage holds no description", context do
        assert AppReset.wait_for_view(fn view -> not view.editing? end)

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo.data in [nil, ""]
               end),
               "the description is " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).data)

        {:ok, context}
      end
    end
  end
end
