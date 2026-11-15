defmodule TodoMe.CreateEveryFieldSpex do
  @moduledoc """
  The New TODO dialog with every field filled in, each through its own
  gesture, and every value checked in the store afterwards.

  From QA shift 20261013-105001 (charter C-04), which drove this by hand and
  found it working: real keystrokes into the title, a two-line description,
  a tag Entered as a chip, Priority and Status chosen with the mouse from
  lists that open upwards, then Create. The title carries the characters
  that are also shortcuts or markup (`n e x / ? j k < >`, quotes, a
  backslash, `<b>&`) so a leak into the keymap or an escaping slip shows up
  as a wrong record, not just a wrong screen.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @row_h 32
  @title ~S(Every field <b>&"q"\ n e x / ? j k < >)

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "Creating a TODO with every field set",
    description: "title, description, tag, priority and status all reach the record",
    tags: [:create, :dialog] do
    scenario "each field through its own gesture" do
      when_ "the dialog is filled in by keyboard and mouse", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)

        Keyboard.type(@title)
        Keyboard.chord(:key_tab)
        Keyboard.type("Two litres")
        Keyboard.chord(:key_enter)
        Keyboard.type("second line")
        Keyboard.chord(:key_tab)
        Keyboard.type("groceries")
        Keyboard.chord(:key_enter)
        Process.sleep(300)

        # Priority's ladder: No priority, P1, P2, P3, … (11 rows, opening up).
        pick_upward!(:dialog_priority_select, 11, 3)
        # Status: Untriaged, In progress, Blocked, Done, Cancelled.
        pick_upward!(:dialog_status_select, 5, 1)

        assert AppReset.view().dialog == :new_todo, "choosing from a list closed the dialog"

        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the record carries every value exactly as entered", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title))
               end),
               "no TODO titled #{inspect(@title)}: a character went astray or Create did nothing"

        todo = AppReset.todo!(@title)
        assert todo.data == "Two litres\nsecond line"
        # Every TODO also carries the system "#TODO" tag.
        assert List.delete(todo.tags, "#TODO") == ["groceries"]
        assert todo.status == "in_progress"
        assert priority_of(todo) in [3, "3"]
        assert AppReset.wait_for_view(fn view -> view.dialog == nil end)
        {:ok, context}
      end
    end
  end

  # The dialog keeps its lists inside the panel, so they open upwards from
  # the control (spex 26 measures the same geometry).
  defp pick_upward!(id, count, index) do
    {x, y} = AppReset.click_element_at!(id)
    Process.sleep(400)
    top = round(y) - div(@row_h, 2) - 1 - count * @row_h
    Probes.click(round(x), top + index * @row_h + div(@row_h, 2))
    Process.sleep(500)
  end

  defp priority_of(%{meta: [meta | _rest]}) when is_map(meta), do: Map.get(meta, "priority")
  defp priority_of(_todo), do: nil
end
