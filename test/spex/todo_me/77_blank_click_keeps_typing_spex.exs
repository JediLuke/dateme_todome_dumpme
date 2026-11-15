defmodule TodoMe.BlankClickKeepsTypingSpex do
  @moduledoc """
  A press on the empty background of the New TODO dialog or the details
  editor is not a request to stop typing: the field that had the keyboard
  keeps it, and the next keystrokes land there.

  QA B-125: the TextField blurred itself on any press outside it, so after a
  click on blank dialog or editor space no field had the keyboard and every
  typed character vanished until Tab.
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

  # A point on the empty strip to the left of a button row: nothing is drawn
  # there, so the press reaches only the background.
  defp blank_left_of!(button_id, dx) do
    {:ok, %{position: %{x: x, y: y}}} =
      ScenicMcp.Tools.hover_element(%{"element_id" => to_string(button_id)})

    {x - dx, y}
  end

  spex "A click on blank space keeps the field typing",
    description: "the keyboard stays with the field after a press on empty background",
    tags: [:keyboard, :mouse, :dialog, :edit] do
    scenario "the New TODO dialog's empty panel" do
      when_ "a title is typed, the empty panel clicked, and typing goes on", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)
        Keyboard.type("Blank click")
        Process.sleep(200)
        # Above Cancel, in the gap under Tags: left of it is "Make subtask
        # of…" now (QA Q-025 piece b), a field, not blank space.
        {x, y} = blank_left_of!(:cancel_todo, 0)
        Probes.click(x, y - 150)
        Process.sleep(500)
        Keyboard.type(" kept")
        Process.sleep(300)
        {:ok, context}
      end

      then_ "the dialog is open, and Enter creates the whole title", context do
        assert AppReset.view().dialog == :new_todo, "the press closed the dialog"
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Blank click kept"))
               end),
               "no TODO titled \"Blank click kept\": " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        {:ok, context}
      end
    end

    scenario "the details editor's empty space" do
      when_ "a TODO is edited, blank editor space clicked, and typing goes on", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Read Widgex guide")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(400)
        Keyboard.type(" one")
        Process.sleep(200)
        {x, y} = blank_left_of!(:cancel_edit, 250)
        Probes.click(x, y)
        Process.sleep(500)
        Keyboard.type(" two")
        Process.sleep(300)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "still editing, and Ctrl+S saves both halves", context do
        assert AppReset.view().editing?, "the press left the editor"
        Keyboard.chord(:key_s, [:ctrl])

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && todo.title == "Read Widgex guide one two"
               end),
               "title is " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title)

        {:ok, context}
      end
    end

    # QA B-201: B-125 left Tags out (a press outside it closes its label
    # band, as a popup's would), so after the press no field had the
    # keyboard: the rest of the label went nowhere and Ctrl+S was deaf.
    scenario "the details editor's empty space, pressed while Tags types" do
      when_ "a TODO's Tags gets blank, blank editor space is pressed, then tag", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Old idea")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(400)
        AppReset.focus_field!(:tag_editor)
        Keyboard.type("blank")
        Process.sleep(300)
        {x, y} = blank_left_of!(:cancel_edit, 250)
        Probes.click(x, y)
        Process.sleep(500)
        Keyboard.type("tag")
        Process.sleep(300)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "Ctrl+S saves, with the whole label", context do
        assert AppReset.view().editing?, "the press left the editor"
        Keyboard.chord(:key_s, [:ctrl])

        assert AppReset.wait_for_view(fn view -> not view.editing? end),
               "Ctrl+S did not save: still editing"

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && "blanktag" in todo.tags
               end),
               "tags are " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).tags)

        {:ok, context}
      end
    end

    # QA B-202: a press on a chip's × removed it but blurred the Tags field,
    # and nothing gave the keyboard back: the next label typed went nowhere
    # and Ctrl+S did nothing.
    scenario "the details editor's chip ×, pressed while Tags types" do
      when_ "a TODO's Tags gets keepme and dropme, dropme's ×, then after", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Cancelled thing")

        assert Enum.all?(todo.tags, &String.contains?(String.downcase(&1), "todo")),
               "the fixture's Cancelled thing has chips already: #{inspect(todo.tags)}"

        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(400)
        # The press lands on the field's left edge and focuses it.
        {fx, fy} = AppReset.click_element_at!(:tag_editor)
        Process.sleep(400)
        Keyboard.type("keepme")
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.type("dropme")
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        # Chips start 178 px right of the field's left edge, 6 px apart; a
        # chip is 8 px a letter plus 22 (keepme: 70, dropme: 70).
        Probes.click(fx + 178 + 70 + 6 + 35, fy + 16)
        Process.sleep(500)
        Keyboard.type("after")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "Ctrl+S saves keepme and after, not dropme", context do
        assert AppReset.wait_for_view(fn view -> not view.editing? end),
               "Ctrl+S did not save: still editing"

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && "after" in todo.tags
               end),
               "tags are " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).tags)

        tags = Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).tags
        assert "keepme" in tags and "dropme" not in tags, "tags are #{inspect(tags)}"
        {:ok, context}
      end
    end

    # QA B-201's dialog half: a press on the empty panel beside the chips
    # left Tags without the keyboard, so the rest of the label was lost.
    scenario "the New TODO dialog's empty panel, pressed while Tags types" do
      when_ "Tags gets pres, the panel right of it is pressed, then sed", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)
        Keyboard.type("Blank tags")
        Process.sleep(200)
        # The press lands on the field's left edge, so it focuses Tags with
        # the caret at the start: press first, then type.
        {fx, fy} = AppReset.click_element_at!(:tag_field)
        Process.sleep(400)
        Keyboard.type("pres")
        Process.sleep(300)
        Probes.click(fx + 300, fy + 16)
        Process.sleep(500)
        Keyboard.type("sed")
        Process.sleep(300)
        Keyboard.chord(:key_enter, [:ctrl])
        {:ok, context}
      end

      then_ "the TODO is created with the whole label", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Blank tags" and "pressed" in &1.tags))
               end),
               "Blank tags: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == "Blank tags")))

        {:ok, context}
      end
    end

    # QA B-202: a press on a chip's × removed it but left no field the
    # keyboard, so the next label typed went nowhere.
    scenario "the New TODO dialog's chip ×, pressed while Tags types" do
      when_ "Tags gets one and two, two's × is pressed, then three", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)
        Keyboard.type("Chip tags")
        Process.sleep(200)
        AppReset.focus_field!(:tag_field)
        Keyboard.type("one")
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.type("two")
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        {fx, fy} = AppReset.click_element_at!(:tag_field)
        Process.sleep(400)
        # Chips start 178 px right of the field's left edge, 6 px apart; a
        # chip is 8 px a letter plus 22 (one: 46).
        Probes.click(fx + 178 + 46 + 6 + 23, fy + 16)
        Process.sleep(500)
        Keyboard.type("three")
        Process.sleep(300)
        Keyboard.chord(:key_enter, [:ctrl])
        {:ok, context}
      end

      then_ "the TODO is created with one and three, not two", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Chip tags"))
               end),
               "no TODO titled \"Chip tags\""

        todo = Enum.find(AppReset.todos().all, &(&1.title == "Chip tags"))

        assert "one" in todo.tags and "three" in todo.tags and "two" not in todo.tags,
               "tags are #{inspect(todo.tags)}"

        {:ok, context}
      end
    end
  end
end
