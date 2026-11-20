defmodule TodoMe.MouseSelectionSpex do
  @moduledoc """
  A drag selects text in a field, and a double-click selects a word: what is
  typed next replaces the selection, and the save stores it.

  Old B-118 (T-19): a press put the caret and dropped any selection, so a drag
  and a double-click selected nothing in any field and Ctrl+C copied nothing;
  Luke drives TodoMe by mouse (D7, D10). Real presses and moves, asserted
  against storage (a write, D8). The points come from each field's own
  origin, not from fixed screen positions.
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

  spex "Selecting with the mouse in the details editor",
    description: "a drag over the title and a double-click on a word select what they cover",
    tags: [:details, :editor, :mouse, :selection] do
    scenario "drag across the whole title, double-click the description's second word" do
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

      when_ "the title is dragged over and replaced, the word double-clicked and replaced",
            context do
        # From left of the title's first character to well right of its last
        # (26 characters are under 260 px at the editor's size), on its row.
        AppReset.focus_field!(:title_editor, {24, 10})
        {x, y} = AppReset.click_element_at!(:title_editor)
        Process.sleep(500)
        Probes.send_mouse_move(x + 2, y + 10)
        Process.sleep(80)
        Probes.mouse_down(x + 2, y + 10)
        Process.sleep(80)

        Enum.each(1..8, fn i ->
          Probes.send_mouse_move(x + 2 + 40 * i, y + 10)
          Process.sleep(30)
        end)

        Probes.mouse_up(x + 322, y + 10)
        Process.sleep(200)
        Keyboard.type("Y")

        # 75 px from the box's origin is inside "distinctive" (characters
        # 3–13) at any of the editor's font sizes. Two presses on one point,
        # well inside the double-click time, after focus has settled.
        AppReset.focus_field!(:description_editor, {75, 10})
        {dx, dy} = AppReset.click_element_at!(:description_editor)
        Process.sleep(600)
        Probes.send_mouse_click(dx + 75, dy + 10)
        Process.sleep(120)
        Probes.send_mouse_click(dx + 75, dy + 10)
        Process.sleep(200)
        Keyboard.type("Q")
        Process.sleep(400)
        Probes.click_element("save_todo")
        {:ok, context}
      end

      then_ "storage holds the title Y and the word replaced by Q", context do
        stored = fn -> Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)) end

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && todo.title != @todo
               end),
               "the save never changed the title: #{inspect(stored.().title)}"

        assert stored.().title == "Y",
               "the drag did not select the title: stored #{inspect(stored.().title)}"

        assert stored.().data == "a Q phrase to search for",
               "the double-click did not select the word: stored #{inspect(stored.().data)}"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
