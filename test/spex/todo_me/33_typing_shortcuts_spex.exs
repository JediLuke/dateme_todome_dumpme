defmodule TodoMe.TypingShortcutsSpex do
  @moduledoc """
  Characters that are also shortcuts, typed into text fields with a real
  keyboard's key press, codepoint and release.

  QA B-002: `?` typed into the New TODO title opened Help and threw the draft
  away, and every list shortcut fired while typing in the details editor
  (`j` moved the cursor, `x` asked to delete). The earlier spex typed bare
  codepoints and could not see either.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Typing shortcut characters",
    description: "a text field keeps every character it is given",
    tags: [:keyboard, :dialog, :edit] do
    scenario "a question mark in a New TODO title" do
      when_ "the dialog is opened and a question is typed and submitted", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)
        Keyboard.type("Is it done? jk x")
        Process.sleep(300)
        {:ok, context}
      end

      then_ "the dialog is still open, not replaced by Help", context do
        assert AppReset.view().dialog == :new_todo
        {:ok, context}
      end

      when_ "enter submits it", context do
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "storage holds the title exactly as typed", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Is it done? jk x"))
               end),
               "no TODO titled \"Is it done? jk x\": #{inspect(Enum.map(AppReset.todos().all, & &1.title))}"

        {:ok, context}
      end
    end

    scenario "shortcut letters in the details title editor" do
      when_ "a TODO is opened for editing and shortcut characters are typed", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Read Widgex guide")
        AppReset.click_todo!(todo.title)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(400)
        cursor = AppReset.todos().cursor
        Keyboard.type(" jk x<>?")
        Process.sleep(300)
        {:ok, Map.merge(context, %{uuid: todo.uuid, cursor: cursor})}
      end

      then_ "nothing outside the editor reacted", context do
        view = AppReset.view()
        assert view.dialog == nil, "a keystroke opened #{inspect(view.dialog)}"
        assert view.editing?, "a keystroke closed the editor"
        assert view.selected_uuid == context.uuid
        assert AppReset.todos().cursor == context.cursor, "typing moved the list cursor"
        {:ok, context}
      end

      # QA B-009: `e` types an `e` here. The status bar offered the editor's
      # keys until T-98 took the hints out: the editor holding the keyboard
      # is now the store's to say, and the bar offers no key at all.
      then_ "the editor holds the keyboard, and the status bar offers no keys", context do
        assert AppReset.view().editing?, "the editor is not open"

        assert AppReset.key_hints() == [],
               "the status bar still offers keys: #{inspect(AppReset.key_hints())}"

        {:ok, context}
      end

      # Failed once, intermittently, with the title unchanged after Save
      # (QA shift 20261013-105001). Waiting for the text here tells the two
      # causes apart: keystrokes lost on the way in, or lost by Save.
      then_ "the editor shows every typed character", context do
        assert AppReset.wait_for_text?("Read Widgex guide jk x<>?"),
               "the typed characters never reached the title editor"

        {:ok, context}
      end

      when_ "the edit is saved", context do
        Probes.click_element("save_todo")
        {:ok, context}
      end

      then_ "storage holds every typed character, and the status is untouched", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 # The caret starts at the end of the title, so typing
                 # appends (QA B-008: it used to start at the beginning).
                 todo && todo.title == "Read Widgex guide jk x<>?"
               end),
               "title is #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title)}"

        todo = Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid))
        assert to_string(todo.status) == "blocked", "a < or > keystroke changed the status"
        {:ok, context}
      end
    end

    # `?` no longer opens anything (QA B-011), so `n` (New TODO) and `c`
    # (Calendar) are the probes that would show a leak.
    scenario "a question and shortcut letters in the search bar" do
      when_ "the search bar is focused and a question with shortcut letters typed", context do
        AppReset.reset_view!()
        Keyboard.type("/")
        assert AppReset.wait_for_view(fn view -> view.focus == :search end)
        Process.sleep(400)
        Keyboard.type("can we? n")
        Process.sleep(300)
        {:ok, context}
      end

      then_ "it is all part of the search, and nothing else opened", context do
        view = AppReset.view()
        assert view.dialog == nil, "a keystroke opened #{inspect(view.dialog)}"
        assert view.mode == :list, "a keystroke switched the view to #{inspect(view.mode)}"

        assert AppReset.wait_for_todos(fn todos -> todos.search == "can we? n" end),
               "search is #{inspect(AppReset.todos().search)}"

        {:ok, context}
      end
    end

    # QA B-015: a click elsewhere blurs the search field, but the bar swallowed
    # its focus_lost, so the store still said :search and every list key was
    # treated as typing into a field that no longer took any — dead until Esc.
    scenario "clicking away from the search bar gives the list its keys back" do
      when_ "the search bar is clicked, then the empty list below the rows", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        assert AppReset.wait_for_view(fn view -> view.focus == :search end)
        todos = AppReset.todos()
        {x, y} = AppReset.row_point(length(todos.visible) + 1)
        Probes.click(x, y)
        Process.sleep(500)
        {:ok, Map.put(context, :cursor, todos.cursor)}
      end

      then_ "the list has the keyboard again", context do
        assert AppReset.wait_for_view(fn view -> view.focus == :list end),
               "focus stayed #{inspect(AppReset.view().focus)} after clicking away"

        {:ok, context}
      end

      when_ "j is pressed", context do
        Keyboard.chord(:key_j)
        {:ok, context}
      end

      then_ "the cursor moves", context do
        assert AppReset.wait_for_todos(fn todos -> todos.cursor != context.cursor end),
               "j did nothing after clicking away from the search bar"

        assert AppReset.todos().search == "", "j went into the search bar"
        {:ok, context}
      end
    end

    # QA B-007: the pane swallowed the field's focus_gained, so the store
    # still said the list had the keyboard and every letter was a command.
    scenario "shortcut letters in the subtask field" do
      when_ "a TODO is open and a subtask is typed and entered", context do
        AppReset.reset_view!()
        parent = AppReset.todo!("Plan the cobalt expedition")
        assert AppReset.wait_for_text?(parent.title)
        AppReset.click_todo!(parent.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == parent.uuid end)
        Process.sleep(600)
        # Through the editor first: leaving it keeps focus at :details, and
        # the move from :details to the field once blurred the field again.
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(400)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        Process.sleep(400)
        cursor = AppReset.todos().cursor
        AppReset.focus_point!(subtask_field_point())
        Process.sleep(300)
        Keyboard.type("charter the boat? x")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, Map.merge(context, %{parent: parent, cursor: cursor})}
      end

      then_ "the subtask exists and nothing else reacted", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, fn todo ->
                   todo.title == "charter the boat? x" and
                     Enum.any?(todo.links || [], &(&1.uuid == context.parent.uuid))
                 end)
               end),
               "no subtask \"charter the boat? x\" under the parent"

        view = AppReset.view()
        assert view.mode == :list, "a keystroke switched the view to #{inspect(view.mode)}"
        assert view.dialog == nil, "a keystroke opened #{inspect(view.dialog)}"
        refute view.editing?, "a keystroke opened the editor"
        assert view.selected_uuid == context.parent.uuid
        assert AppReset.todos().cursor == context.cursor, "typing moved the list cursor"
        {:ok, context}
      end

      when_ "escape is pressed", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the field gives the keyboard back to the list", context do
        assert AppReset.wait_for_view(fn view -> view.focus == :list end)
        {:ok, context}
      end
    end
  end

  # The subtask field sits at the pane's bottom-left (see spex 29).
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 52}, else: {x, y}
    {sx + 120, sy + 16}
  end
end
