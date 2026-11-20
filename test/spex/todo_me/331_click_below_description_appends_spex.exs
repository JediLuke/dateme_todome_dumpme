defmodule TodoMe.ClickBelowDescriptionAppendsSpex do
  @moduledoc """
  A press in the empty part of the details editor's description box, below
  its text, puts the caret at the end of the text: what is typed next is
  appended, and the save stores it after the old words.

  From QA on T-13 (old B-070; comments of 2026-11-19 22:45 and 2026-11-20
  08:46, INBOX U-112): the box is ~470 px tall with a line in it, so nearly
  every press in it is below the text. The press read the row under it as
  empty and put the caret at column 1 of the last line, and the save stored
  the typing spliced in front of it ("QQkitchen"). A real press, asserted
  against storage (a write, D8).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @todo "Fix the leaking tap"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A press below the description's text appends",
    description: "the typing lands after the stored description, not in front of it",
    tags: [:details, :editor, :mouse, :caret] do
    scenario "Edit, press low in the description box, left of the text's end, type, save" do
      given_ "the editor is open on a TODO with a one-line description", context do
        AppReset.reset_view!()
        todo = AppReset.todo!(@todo)
        assert todo.data == "kitchen", "the fixture changed: #{inspect(todo.data)}"
        AppReset.click_todo!(@todo)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid)), "the TODO did not open"
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "the editor did not open"
        Process.sleep(400)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "the box is pressed well below its one line, left of where it ends", context do
        # The box is ~470 px tall at 1680×1005 with one 20 px line in it
        # (it spans y 204–674), so 160 px below its origin is well under the
        # text and well inside the box. x is inside "kitchen"'s columns, so
        # this is not the press right of a line's end that always worked.
        # `focus_field!` presses the box's origin, then that point.
        AppReset.focus_field!(:description_editor, {24, 160})
        Keyboard.type("QQ")
        Process.sleep(400)
        Probes.click_element("save_todo")
        {:ok, context}
      end

      then_ "storage holds the description with the typing after it", context do
        stored = fn ->
          Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).data
        end

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && todo.data != "kitchen"
               end),
               "the save never changed the description: #{inspect(stored.())}"

        assert stored.() == "kitchenQQ",
               "the typing was not appended: the stored description is #{inspect(stored.())}"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
