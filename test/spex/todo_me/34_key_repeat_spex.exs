defmodule TodoMe.KeyRepeatSpex do
  @moduledoc """
  A held key auto-repeats: the driver sends one press, a repeat (value 2) per
  tick, then the release.

  QA B-017: every command honoured repeats. Holding space on a row flipped
  its completion at the repeat rate, so where it ended depended on how long
  the key was held; holding Enter to create a TODO sent the trailing repeats
  to the list, which opened whatever the cursor was on. Only cursor movement
  repeats now.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Holding a key",
    description: "a held key acts once, except movement",
    tags: [:keyboard, :complete, :dialog] do
    scenario "holding space on a row completes it once" do
      when_ "the cursor is put on an open TODO and space is held", context do
        AppReset.reset!()
        todo = AppReset.todo!("Write TodoMe spex")
        assert is_nil(todo.status)
        AppReset.click_todo!(todo.title)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end)
        assert AppReset.wait_for_todos(fn todos -> todos.cursor == todo.uuid end)

        # One press and three repeats: four toggles would land back on open.
        Keyboard.hold(" ", 3)
        Process.sleep(800)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "storage holds it done, toggled once", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && todo.status == "done"
               end),
               "status is #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).status)}"

        {:ok, context}
      end
    end

    scenario "holding Enter to create a TODO creates one and opens nothing" do
      when_ "a title is typed into New TODO and Enter is held", context do
        AppReset.reset!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)
        Keyboard.type("Held enter")
        Keyboard.hold(:key_enter, 5)
        Process.sleep(800)
        {:ok, context}
      end

      then_ "exactly one TODO was created", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.count(todos.all, &(&1.title == "Held enter")) == 1
               end)

        {:ok, context}
      end

      then_ "the repeats did not open a TODO behind the closed dialog", context do
        view = AppReset.view()
        assert view.dialog == nil
        assert view.selected_uuid == nil, "a repeat opened #{inspect(view.selected_uuid)}"
        {:ok, context}
      end
    end

    # Only commands drop repeats; a text field takes every one (shift
    # 20261014-085001, P2-06). A held Backspace that acted once would leave
    # "Held backspacezz".
    scenario "holding Backspace in a text field deletes once per repeat" do
      when_ "New TODO's title has three stray letters and Backspace is held", context do
        AppReset.reset!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)
        Keyboard.type("Held backspacezzz")
        # One press and two repeats.
        Keyboard.hold(:key_backspace, 2)
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "storage holds the title without the three letters", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Held backspace"))
               end),
               "titles: #{inspect(Enum.map(AppReset.todos().all, & &1.title))}"

        {:ok, context}
      end
    end

    scenario "holding j still walks the cursor down" do
      when_ "j is held from the first row", context do
        AppReset.reset!()
        first = AppReset.todos().visible |> hd()
        AppReset.click_todo!(first.title)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_todos(fn todos -> todos.cursor == first.uuid end)
        Keyboard.hold("j", 3)
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the cursor moved four rows", context do
        todos = AppReset.todos()
        index = Enum.find_index(todos.visible, &(&1.uuid == todos.cursor))
        assert index == 4, "cursor is on row #{inspect(index)}"
        {:ok, context}
      end
    end
  end
end
