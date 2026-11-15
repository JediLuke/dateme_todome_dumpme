defmodule TodoMe.DialogListsKeyboardSpex do
  @moduledoc """
  The New TODO dialog's Priority and Status lists, driven with the keyboard
  alone: no click anywhere, from `n` to the record in the store.

  From QA B-024 (shift 20261013-105001): Tab walked only the three text
  fields, the lists opened only on a click, and an open list closed on any
  key, so a priority could not be set at creation without the mouse. U-004
  says the core has to work with the keyboard alone.

  Keys go in as real press/release sequences (`Keyboard`), the way GLFW
  delivers them, so a key that leaks past an open list into the title shows
  up as a wrong record.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "Dialog lists from the keyboard",
    description: "Tab reaches Priority and Status; Down, Up, Enter, Space and Esc work them",
    tags: [:create, :dialog, :keyboard] do
    scenario "priority and status chosen without the mouse" do
      when_ "the dialog is filled in and created by keyboard alone", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)

        Keyboard.type("Keyboard lists")
        # Title → description → tags → Priority.
        tab(3)
        # Down opens the list on the current value ("No priority"), two more
        # Downs reach P2, Enter takes it.
        keys([:key_down, :key_down, :key_down, :key_enter])
        # Priority → Status. Space opens it on "Untriaged"; Down is
        # "In progress".
        tab(1)
        keys([:key_space, :key_down, :key_enter])
        # A letter on a closed list goes nowhere; Tab passes "Make subtask
        # of…" (QA Q-025 piece b) and wraps to the title, where Enter creates.
        Keyboard.type("z")
        tab(2)
        keys([:key_enter])
        {:ok, context}
      end

      then_ "the record has the chosen priority and status, and an untouched title", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &String.starts_with?(&1.title, "Keyboard lists"))
               end),
               "no TODO was created: the keyboard never got back to the title to press Enter"

        todo = Enum.find(AppReset.todos().all, &String.starts_with?(&1.title, "Keyboard lists"))

        assert todo.title == "Keyboard lists",
               "a key leaked into the title: #{inspect(todo.title)}"

        assert priority_of(todo) in [2, "2"], "priority was #{inspect(priority_of(todo))}, not P2"
        assert todo.status == "in_progress", "status was #{inspect(todo.status)}"
        {:ok, context}
      end
    end

    scenario "Up and Esc on a list opened from the keyboard" do
      when_ "Priority is opened, moved, then escaped; Status is moved up and taken", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)

        Keyboard.type("Escaped list")
        tab(3)
        # Esc with the list open closes only the list: the move is dropped
        # and the dialog, draft and all, stays.
        keys([:key_enter, :key_down, :key_down, :key_esc])
        Process.sleep(300)
        assert AppReset.view().dialog == :new_todo, "Esc on an open list closed the dialog"

        # Focus stayed on Priority; Tab goes on to Status. Up from
        # "Untriaged" stays at the top of the list.
        tab(1)
        keys([:key_down, :key_up, :key_up, :key_down, :key_down, :key_space])
        # Status → "Make subtask of…" (QA Q-025 piece b) → the title.
        tab(2)
        keys([:key_enter])
        {:ok, context}
      end

      then_ "priority is still unset and status is the second option down", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Escaped list"))
               end),
               "no TODO was created: Esc closed the dialog or the keyboard got stuck"

        todo = AppReset.todo!("Escaped list")

        assert priority_of(todo) == nil,
               "Esc kept the highlighted priority: #{inspect(priority_of(todo))}"

        # Untriaged, In progress, Blocked: Up twice from the top stays on
        # Untriaged, Down twice lands on Blocked.
        assert todo.status == "blocked", "status was #{inspect(todo.status)}"
        {:ok, context}
      end
    end

    scenario "a list opened by mouse takes the keyboard" do
      when_ "Priority is clicked open, then everything else is keyboard", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)

        Keyboard.type("Mixed")
        Process.sleep(200)
        # The click blurs the title; Tab must carry on from Priority, not
        # from the title it left.
        AppReset.click_element_at!(:dialog_priority_select)
        Process.sleep(400)
        keys([:key_down, :key_down, :key_enter])
        tab(1)
        keys([:key_down, :key_down, :key_enter])
        # Status → "Make subtask of…" (QA Q-025 piece b) → the title.
        tab(2)
        Keyboard.type(" one")
        keys([:key_enter])
        {:ok, context}
      end

      then_ "Tab went on from the clicked list and back round to the title", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &String.starts_with?(&1.title, "Mixed"))
               end),
               "no TODO was created: Tab after a mouse-opened list went somewhere else"

        todo = Enum.find(AppReset.todos().all, &String.starts_with?(&1.title, "Mixed"))
        assert todo.title == "Mixed one", "the keys went astray: #{inspect(todo.title)}"
        assert priority_of(todo) in [2, "2"], "priority was #{inspect(priority_of(todo))}, not P2"
        assert todo.status == "in_progress", "status was #{inspect(todo.status)}"
        {:ok, context}
      end
    end

    # QA B-147: once the keyboard had left the title, nothing in the dialog
    # created. Ctrl+Enter was ignored on the lists and typed a newline into
    # the description.
    scenario "Ctrl+Enter creates from whichever field has the keyboard" do
      when_ "one TODO is created from Status and one from the description", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)

        Keyboard.type("Created from Status")
        # Title → description → tags → Priority → Status.
        tab(4)
        keys([:key_space, :key_down, :key_enter])
        Keyboard.chord(:key_enter, [:ctrl])

        created_from_status? =
          AppReset.wait_for_todos(fn todos ->
            Enum.any?(todos.all, &(&1.title == "Created from Status"))
          end)

        Process.sleep(400)
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)
        Keyboard.type("Created from the description")
        tab(1)
        Keyboard.type("line one")
        keys([:key_enter])
        Keyboard.type("line two")
        Keyboard.chord(:key_enter, [:ctrl])

        created_from_description? =
          AppReset.wait_for_todos(fn todos ->
            Enum.any?(todos.all, &(&1.title == "Created from the description"))
          end)

        # The next dialog starts clean: nothing of the last draft comes back.
        # Ctrl+Enter with no title is refused and hands the title the
        # keyboard, without adding a newline to the description.
        Process.sleep(400)
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)
        tab(1)
        Keyboard.type("kept")
        Keyboard.chord(:key_enter, [:ctrl])
        Process.sleep(400)
        Keyboard.type("After the shortcut")
        keys([:key_enter])

        {:ok,
         Map.merge(context, %{
           from_status?: created_from_status?,
           from_description?: created_from_description?
         })}
      end

      then_ "all three are stored as typed, with no stray newline or leftover draft", context do
        assert context.from_status?, "Ctrl+Enter on Status created nothing"
        assert AppReset.todo!("Created from Status").status == "in_progress"

        assert context.from_description?, "Ctrl+Enter in the description created nothing"
        todo = AppReset.todo!("Created from the description")

        assert todo.data == "line one\nline two",
               "Ctrl+Enter wrote into the description: #{inspect(todo.data)}"

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "After the shortcut"))
               end)

        assert AppReset.todo!("After the shortcut").data == "kept",
               "the last draft came back, or the refused Ctrl+Enter left a newline: " <>
                 inspect(AppReset.todo!("After the shortcut").data)

        {:ok, context}
      end
    end
  end

  defp tab(times) do
    Enum.each(1..times, fn _ ->
      Keyboard.chord(:key_tab)
      Process.sleep(200)
    end)
  end

  defp keys(keys) do
    Enum.each(keys, fn key ->
      Keyboard.chord(key)
      Process.sleep(200)
    end)
  end

  defp priority_of(%{meta: [meta | _rest]}) when is_map(meta), do: Map.get(meta, "priority")
  defp priority_of(_todo), do: nil
end
