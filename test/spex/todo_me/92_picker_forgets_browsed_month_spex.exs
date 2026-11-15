defmodule TodoMe.PickerForgetsBrowsedMonthSpex do
  @moduledoc """
  A Due calendar browsed to another month and closed without a pick opens on
  today's month for the next TODO with no Due date.

  From QA B-081 (shift 20261013-211001): the pane keeps one picker per field,
  and the picker kept the month it was last browsed to, through the Esc and
  the switch to another TODO, so "the 20th" picked there was next month's.
  Fixed upstream in scenic-widget-contrib `d77a40b` (the pin `dae0a04`).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  # Window points at 1680×1005, as spex 62: the Due picker's button and,
  # from it, the open calendar's next-month arrow.
  @due_button {945, 336}
  @next_month_offset {132, 36}
  @months ~w(January February March April May June July August September October November December)

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  spex "The Due calendar forgets a browsed month",
    description: "Esc after browsing, then another dateless TODO: today's month",
    tags: [:dates] do
    scenario "browse to next month, Esc, open another TODO with no Due date" do
      given_ "the cobalt expedition's Due calendar browsed one month ahead", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(600)

        today = AppReset.todos().today
        this_month = Date.beginning_of_month(today)
        next_month = this_month |> Date.add(31) |> Date.beginning_of_month()

        todo = AppReset.todo!("Plan the cobalt expedition")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        Process.sleep(400)

        {bx, by} = @due_button
        Probes.click(bx, by)
        assert wait_for_month(this_month), "the first open is not on today's month"

        {dx, dy} = @next_month_offset
        Probes.click(bx + dx, by + dy)

        # The check below can only see the bug if this one reads the heading.
        assert wait_for_month(next_month),
               "the arrow did not browse to #{inspect(next_month)}: " <> inspect(shown_month())

        {:ok, Map.merge(context, %{this_month: this_month})}
      end

      when_ "Esc closes it without a pick and another dateless TODO's calendar opens",
            context do
        Keyboard.chord(:key_esc)

        assert poll(fn -> shown_month() == nil end),
               "Esc left a calendar open on " <> inspect(shown_month())

        other = AppReset.todo!("Old idea")
        AppReset.click_todo!(other.title)
        assert AppReset.wait_for_view(&(&1.selected_uuid == other.uuid))
        Process.sleep(400)

        {bx, by} = @due_button
        Probes.click(bx, by)

        {:ok, context}
      end

      then_ "it shows today's month", context do
        assert wait_for_month(context.this_month),
               "the calendar opened on #{inspect(shown_month())}, " <>
                 "not today's month #{inspect(context.this_month)}"

        Keyboard.chord(:key_esc)
        {:ok, context}
      end
    end
  end

  defp wait_for_month(month), do: poll(fn -> shown_month() == month end)

  defp poll(fun, tries \\ 60) do
    cond do
      fun.() -> true
      tries == 0 -> false
      true -> Process.sleep(50) && poll(fun, tries - 1)
    end
  end

  # The open calendar's heading, "October 2026", as that month's first day.
  defp shown_month do
    Enum.find_value(ScenicMcp.Query.rendered_text_list(), fn text ->
      with [_all, name, year] <- Regex.run(~r/^([A-Z][a-z]+) (\d{4})$/, text),
           month when is_integer(month) <- Enum.find_index(@months, &(&1 == name)) do
        Date.new!(String.to_integer(year), month + 1, 1)
      else
        _not_a_heading -> nil
      end
    end)
  end
end
