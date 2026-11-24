defmodule TodoMe.ThemeSwitchKeepsDescriptionScrollSpex do
  @moduledoc """
  A Day / Night switch changes colour only, the editor's description box's
  scroll included (T-177 part 4b; shell spec §4, §7 item 11, the designer's
  widening of 2026-11-24 19:05). The switch rebuilds every layer, and the
  box's scroll lived only in contrib's text field: a description typed past
  the box's foot came back at its first line after Day, with the caret
  after the last line out of view.

  By mouse and keyboard, as Luke works: a press on the row, Edit, a press in
  the description, lines typed past its foot, ⋯, Day. The box's scroll is
  read from what it draws (its script: the scissor, then the scroll's
  translate), after its fill has turned to day, so it can't pass on the old
  box. Then a typed word lands where the caret was, after `line 35` and
  before the stored text (the put alone would leave it at the text's end),
  and Save stores it there.

  Before that word, the box must also be scrollable as drawn (part 4c): its
  scrollbar drawn, and the wheel taking it up and back down to `line 35`.
  Contrib's text field measured its content only on a key, so the rebuilt
  box, born with the short stored text, drew no bar and its wheel stopped at
  the stored text's foot until something was typed.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @title "Old idea"
  @lines 35
  @tail " X379"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    ViewportResizer.resize(1680, 1005)
    Process.sleep(900)
    on_exit(fn -> ViewStore.set_theme(:night) end)
    :ok
  end

  spex "A theme switch keeps the description box's scroll",
    description:
      "a description scrolled to its caret is still scrolled there after Day (T-177 4b)",
    tags: [:menubar, :mouse, :theme, :edit] do
    scenario "35 lines typed in the description, then Day" do
      given_ "night, the editor open, and lines typed past the box's foot", context do
        reset_at_night!()
        todo = AppReset.todo!(@title)
        AppReset.click_todo!(@title)
        Process.sleep(600)
        AppReset.press_element!(:edit_todo)
        assert AppReset.wait_for_view(& &1.editing?), "Edit did not open the editor"
        Process.sleep(500)
        # The press puts the caret before the stored text, so the lines go
        # in above it and the caret stays after `line 35`, not at the end:
        # where the typed word lands after the switch says the caret came back.
        AppReset.focus_field!(:description_editor)

        for n <- 1..@lines do
          Keyboard.chord(:key_enter)
          Keyboard.type("line " <> String.pad_leading(Integer.to_string(n), 2, "0"))
        end

        assert AppReset.wait_for_view(& &1.pane_unsaved?), "the typing never reached the pane"
        Process.sleep(400)
        before = box()
        assert before.scroll_y > 0, "the typing did not scroll the box: #{inspect(before)}"

        {:ok,
         Map.merge(context, %{
           uuid: todo.uuid,
           before: before,
           count: length(AppReset.todos().all)
         })}
      end

      when_ "⋯ opens the menu and Day is pressed", context do
        switch_to!(:day)
        {:ok, context}
      end

      then_ "the new box is scrolled where the old one was, and typing lands after the last line",
            context do
        assert wait_until(fn -> box().fill != context.before.fill end),
               "the description box never drew by day: #{inspect(box())}"

        assert wait_until(fn -> box().scroll_y == context.before.scroll_y end),
               "the switch lost the description's scroll: it was #{context.before.scroll_y}, " <>
                 "it is #{box().scroll_y}"

        assert AppReset.wait_for_view(&(&1.editing? and &1.pane_unsaved?)),
               "the switch threw the edit away"

        assert wait_until(fn -> box().scrollbar? end),
               "the description box drew no scrollbar after the switch"

        wheel_box(3)

        assert wait_until(fn -> box().scroll_y < context.before.scroll_y end),
               "the wheel did not move the box up: #{inspect(box())}"

        wheel_box(-30)

        assert wait_until(fn -> box().scroll_y >= context.before.scroll_y end),
               "the wheel could not take the box back down to line #{@lines}: it was " <>
                 "#{context.before.scroll_y}, it is #{box().scroll_y}"

        Keyboard.type(@tail)
        Process.sleep(400)
        AppReset.press_element!(:save_todo)

        assert AppReset.wait_for_todos(
                 fn snap ->
                   length(snap.all) == context.count and
                     String.contains?(
                       Enum.find(snap.all, &(&1.uuid == context.uuid)).data || "",
                       "line 35" <> @tail <> "no priority"
                     )
                 end,
                 5_000
               ),
               "the typed word did not land after line 35, or a TODO went missing: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).data)

        reset_at_night!()
        {:ok, context}
      end
    end
  end

  # The description box as drawn: its fill, its scroll (the translate
  # straight after its scissor, `{0, -offset_y}`), and whether it draws its
  # scrollbar (contrib's track and thumb, 10 px wide rounded rectangles).
  defp box do
    {:ok, vp} = Scenic.ViewPort.info(:main_viewport)

    case :ets.lookup(vp.script_table, "description_editor") do
      [{_id, script, _owner}] ->
        fill = Enum.find_value(script, &(match?({:fill_color, _}, &1) && elem(&1, 1)))

        scroll_y =
          script
          |> Enum.drop_while(&(not match?({:scissor, _}, &1)))
          |> Enum.find_value(fn
            {:translate, {_x, y}} -> -y
            _other -> nil
          end)

        scrollbar? =
          Enum.count(script, &match?({:draw_rrect, {10, _h, _r, _flag}}, &1)) >= 2

        %{fill: fill, scroll_y: scroll_y, scrollbar?: scrollbar?}

      [] ->
        %{fill: nil, scroll_y: nil, scrollbar?: false}
    end
  end

  # Real wheel notches over the box's middle (Scenic's wheel is positive-up).
  # The pointer goes there first, as a hand's would.
  defp wheel_box(notches) do
    {:ok, %{position: %{x: x, y: y}}} =
      ScenicMcp.Tools.hover_element(%{"element_id" => "description_editor"})

    Process.sleep(80)
    step = if notches < 0, do: -1, else: 1

    for _ <- 1..abs(notches) do
      Probes.send_scroll(0, step, x, y)
      Process.sleep(60)
    end

    Process.sleep(400)
  end

  defp wait_until(fun, timeout_ms \\ 4_000) do
    deadline = System.monotonic_time(:millisecond) + timeout_ms

    Stream.repeatedly(fn ->
      fun.() || (Process.sleep(100) && false)
    end)
    |> Enum.find(fn ok -> ok or System.monotonic_time(:millisecond) > deadline end)
  end

  defp reset_at_night! do
    AppReset.reset!()
    AppReset.reset_view!()
    assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"
    Process.sleep(600)
  end

  defp switch_to!(mode) do
    {x, y} = AppReset.element_point!(:main_menu_button)
    Probes.click(x, y)
    assert AppReset.wait_for_text?("Keyboard shortcuts"), "the dots opened no menu"
    Process.sleep(300)
    {x, y} = AppReset.element_point!({:main_menu_theme, mode})
    Probes.click(x, y)
    assert AppReset.wait_for_view(&(&1.theme == mode)), "the press on #{mode} did not switch"
    Process.sleep(900)
  end
end
