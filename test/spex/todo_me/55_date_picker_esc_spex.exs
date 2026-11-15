defmodule TodoMe.DatePickerEscSpex do
  @moduledoc """
  Esc with a date picker's calendar open closes only the calendar (U-003).
  A second Esc is the usual Back.

  From QA B-014 (shift 20261013-092001): the contrib `DatePicker` took no
  capture while open, so its Esc reached the root as Back: in the New TODO
  dialog that threw the typed draft away, and in the details pane it closed
  the pane. Fixed in contrib `e4534ee` (Q-002), which the pin bump brought in.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  # Window points at 1680×1005 (BUGS.md B-014, B-046).
  @dialog_due_button {1010, 684}
  @details_due_button {945, 336}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  spex "Esc on an open date picker",
    description: "closes only the calendar",
    tags: [:dates, :esc] do
    scenario "in the New TODO dialog the dialog and its draft survive" do
      given_ "a typed title and the dialog's Due calendar open", context do
        AppReset.reset_view!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(600)
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        Keyboard.type("Picker draft")
        {x, y} = @dialog_due_button
        Probes.click(x, y)
        Process.sleep(500)
        {:ok, context}
      end

      when_ "Esc is pressed", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the dialog is still open, and Create writes the draft", context do
        # The root handles Esc in its own process: give a wrong Back time to land.
        Process.sleep(700)

        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end),
               "Esc on the open calendar closed the dialog"

        Probes.click_element("create_todo")

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Picker draft"))
               end),
               "Create after the calendar's Esc did not write the typed draft"

        {:ok, context}
      end
    end

    scenario "in the details pane the pane stays, and a second Esc closes it" do
      given_ "a TODO open in the details pane with its Due calendar open", context do
        MemexSeeder.reset!()
        AppReset.reset_view!()
        todo = AppReset.todo!("Plan the cobalt expedition")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)
        {x, y} = @details_due_button
        Probes.click(x, y)
        Process.sleep(500)
        {:ok, Map.put(context, :todo, todo)}
      end

      when_ "Esc is pressed once", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the pane is still open on that TODO", context do
        Process.sleep(700)

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.todo.uuid end),
               "Esc on the open calendar closed the details pane"

        {:ok, context}
      end

      when_ "Esc is pressed again", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the usual Back closes the pane", context do
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end),
               "the second Esc did not close the details pane"

        {:ok, context}
      end
    end

    # Q-002: the picker used to start its grid at the selected day, so a TODO
    # due on the 18th showed a month with the 1st to the 17th missing.
    scenario "a TODO with a due date opens its calendar on the whole month" do
      given_ "a TODO with a due date open in the details pane", context do
        MemexSeeder.reset!()
        AppReset.reset_view!()
        todo = AppReset.todo!("Pay the electricity bill")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)
        {:ok, Map.merge(context, %{due: due_of(todo), before: day_numbers()})}
      end

      when_ "its Due calendar is opened", context do
        {x, y} = @details_due_button
        Probes.click(x, y)
        Process.sleep(500)
        {:ok, context}
      end

      then_ "every day of the month up to the due day is drawn", context do
        added = day_numbers() -- context.before
        missing = Enum.to_list(1..context.due.day) -- added

        assert missing == [],
               "the calendar for #{context.due} is missing days #{inspect(missing)}"

        Keyboard.chord(:key_esc)
        {:ok, context}
      end
    end
  end

  defp due_of(todo) do
    # The snapshot's meta is a list of maps.
    case todo.meta |> List.wrap() |> Enum.find_value(&Map.get(&1, "due_date")) do
      %Date{} = date -> date
      iso when is_binary(iso) -> iso |> String.slice(0, 10) |> Date.from_iso8601!()
    end
  end

  # Every on-screen text that is a bare day number, repeats kept.
  defp day_numbers do
    for {_y, texts} <- ScenicMcp.Query.text_by_lines(),
        text <- texts,
        {day, ""} <- [Integer.parse(text)],
        day in 1..31,
        do: day
  end
end
