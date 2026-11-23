defmodule TodoMe.DropdownHoverSpex do
  @moduledoc """
  Dropdown hover, done with captured input.

  From the 2026-08-30 QA report: the open list did not highlight the hovered
  option, and the rows *underneath* the list still hovered as the pointer
  moved. Both were one architectural gap — the widget's transparent scrim
  never received `:cursor_pos` positionally, and nothing stopped the list
  pane's globally-requested input reacting beneath the menu. The fix is the
  quillex-style one the report suggested: the parent captures
  `[:cursor_pos, :cursor_button]` for the life of the open list and resolves
  everything by geometry.

  Highlight and non-highlight are pixel facts, so they are asserted from
  screenshots via `TodoMe.TestHelpers.Png` — ids cannot say what colour a
  row was painted.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, Png}

  # The filter control sits at pane-local (322, 10), 220x32; the tools bar
  # starts at the window's top (no title bar since T-95 part 2), and the list
  # opens one pixel below the control.
  @option_x 432
  @list_top 10 + 32 + 1
  @row_h 32

  # Theme colours the assertions look for.
  @hover_fill {48, 51, 63}
  @row_hover_fill {54, 58, 71}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset_with_bulk!(30)
    :ok
  end

  spex "Dropdown hover",
    description: "the hovered option lights up; the rows beneath do not",
    tags: [:journey, :dropdown] do
    scenario "hovering an open list" do
      when_ "the filter list is open and the pointer rests on Overdue", context do
        AppReset.reset_view!()
        Probes.click_element("filter_select")
        Process.sleep(500)

        # "Random 20" exists on screen only while this list is open.
        assert AppReset.wait_for_text?("Random 20")

        Probes.send_mouse_move(@option_x, option_centre(7))
        Process.sleep(400)

        {:ok, shot} = screenshot("/tmp/spex26_hover.png")
        {:ok, Map.put(context, :shot, shot)}
      end

      then_ "the Overdue option is painted in the hover colour", context do
        assert colour_in_band?(context.shot, @hover_fill, 340..520, band(7)),
               "the pointer is on an option and nothing is highlighted"

        {:ok, context}
      end

      then_ "no other option is painted in it", context do
        refute colour_in_band?(context.shot, @hover_fill, 340..520, band(3)),
               "an option the pointer is not on carries the hover colour"

        {:ok, context}
      end

      then_ "the row underneath the list is not hovered", context do
        # Pre-fix, the row sharing the pointer's y lit up across its whole
        # width. Sample it well clear of the list.
        refute colour_in_band?(context.shot, @row_hover_fill, 700..1400, band(7)),
               "the row beneath the open list is hover-highlighted — input " <>
                 "is leaking through the menu"

        {:ok, context}
      end
    end

    scenario "clicking outside closes without choosing" do
      when_ "the pointer clicks far from the open list", context do
        Probes.click(1200, 600)
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the list is gone and the filter did not change", context do
        assert AppReset.wait_for_no_text?("Random 20"),
               "the outside click did not close the list"

        assert AppReset.todos().filter == :all,
               "dismissing the list changed the filter"

        {:ok, context}
      end

      then_ "the app is not deaf afterwards — the capture was released", context do
        # If close forgot release_input, this click would vanish into the
        # tools bar instead of opening the TODO.
        todo = AppReset.todo!(MemexSeeder.bulk_title(1))
        AppReset.click_todo!(todo.title)

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end),
               "a click after dismissing the menu did nothing: the input " <>
                 "capture leaked"

        {:ok, context}
      end
    end

    scenario "hover-then-click chooses" do
      when_ "Overdue is clicked at its hovered position", context do
        AppReset.reset_view!()
        Probes.click_element("filter_select")
        Process.sleep(500)
        Probes.send_mouse_move(@option_x, option_centre(7))
        Process.sleep(300)
        Probes.click(@option_x, option_centre(7))
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the filter is Overdue and the list is closed", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "is:overdue" end)
        assert AppReset.wait_for_no_text?("Random 20")
        {:ok, context}
      end
    end

    # B-010 / INBOX U-001: "it works the first time, but after that if I
    # hover over it it also highlights the list in the background and doesnt
    # pick up the mouseover in the dropdown".
    scenario "the same list, opened a second time" do
      when_ "Filter is used once, reopened, and the pointer rests on Done", context do
        AppReset.reset_view!()
        AppReset.choose_option!(:filter_select, 7)
        assert AppReset.wait_for_todos(fn todos -> todos.search == "is:overdue" end)

        Probes.click_element("filter_select")
        assert AppReset.wait_for_text?("Random 20")
        Probes.send_mouse_move(@option_x, option_centre(12))
        Process.sleep(400)

        {:ok, shot} = screenshot("/tmp/spex26_second_open.png")
        {:ok, Map.put(context, :shot, shot)}
      end

      then_ "Done is lit, and the row beneath is not", context do
        assert mostly_colour?(context.shot, @hover_fill, 340..520, band(12)),
               "the second time the list opened, hover did nothing"

        refute colour_in_band?(context.shot, @row_hover_fill, 700..1400, band(12)),
               "the second time the list opened, hover reached the rows behind it"

        {:ok, context}
      end

      then_ "clicking Done chooses it", context do
        Probes.click(@option_x, option_centre(12))

        assert AppReset.wait_for_todos(fn todos -> todos.search == "status:done" end),
               "the second time the list opened, clicking an option did nothing"

        assert AppReset.wait_for_no_text?("Random 20")
        {:ok, context}
      end
    end

    # B-012 / INBOX U-003: "pressing escape should get us out of any
    # dropdowns if they're active". Esc closes only the open list; the next
    # Esc is the usual Back.
    scenario "Esc closes an open toolbar list, and only the list" do
      when_ "a TODO is open, Filter is opened, and Esc is pressed", context do
        AppReset.reset_view!()
        todo = AppReset.todo!(MemexSeeder.bulk_title(2))
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)

        Probes.click_element("filter_select")
        assert AppReset.wait_for_text?("Random 20")
        Keyboard.chord(:key_esc)
        Process.sleep(400)
        {:ok, Map.put(context, :todo, todo)}
      end

      then_ "the list is closed and the details pane is still open", context do
        assert AppReset.wait_for_no_text?("Random 20"), "Esc did not close the open list"

        assert AppReset.view().selected_uuid == context.todo.uuid,
               "Esc closed the details pane underneath the list as well"

        assert AppReset.todos().search == "", "Esc on the list chose something"
        {:ok, context}
      end

      then_ "the pointer works again, so the capture went with it", context do
        Probes.send_mouse_move(@option_x, option_centre(7))
        Process.sleep(200)
        Probes.click_element("sort_select")
        assert AppReset.wait_for_text?("Title Z-A"), "after Esc, the next list would not open"
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_no_text?("Title Z-A")
        {:ok, context}
      end

      then_ "the next Esc is the usual Back", context do
        Keyboard.chord(:key_esc)

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end),
               "with no list open, Esc no longer closed the details pane"

        {:ok, context}
      end
    end

    # B-012 for the details pane. "Blocked" and "In progress" are also on
    # the parked board and the list cards, so text can't tell whether the
    # list is open. Pixels can (the pointer resting on Done paints that row
    # in the hover colour only while the list is drawn), and so can a click
    # where Done was, which a list still open would take as a choice.
    scenario "Esc closes the details pane's Status and Priority lists, and only the list" do
      when_ "a TODO is open, its Status list is opened, and Esc is pressed", context do
        AppReset.reset_view!()
        todo = AppReset.todo!(MemexSeeder.bulk_title(3))
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(300)

        {x, y} = AppReset.click_element_at!(:status_select)
        {x, y} = {round(x), round(y)}
        Probes.send_mouse_move(x, details_option_centre(y, 3))
        Process.sleep(300)

        {:ok, shot} = screenshot("/tmp/spex26_status_open.png")

        assert mostly_colour?(shot, @hover_fill, (x - 60)..(x + 60), details_band(y, 3)),
               "the Status list did not open, or did not light Done under the pointer"

        Keyboard.chord(:key_esc)
        Process.sleep(400)
        {:ok, Map.merge(context, %{todo: todo, x: x, y: y})}
      end

      then_ "the list is closed, the TODO is still open, and nothing changed", context do
        %{todo: todo, x: x, y: y} = context

        assert AppReset.view().selected_uuid == todo.uuid,
               "Esc closed the details pane underneath the Status list as well"

        {:ok, shot} = screenshot("/tmp/spex26_status_closed.png")

        refute mostly_colour?(shot, @hover_fill, (x - 60)..(x + 60), details_band(y, 3)),
               "Esc did not close the Status list"

        Probes.click(x, details_option_centre(y, 3))
        Process.sleep(400)

        assert AppReset.todo!(todo.title).meta == todo.meta,
               "a click where Done was still chose it: the list was open but undrawn"

        assert AppReset.view().selected_uuid == todo.uuid
        {:ok, context}
      end

      then_ "Esc on the Priority list closes only that list", context do
        %{todo: todo} = context
        {px, py} = AppReset.click_element_at!(:priority_select)
        {px, py} = {round(px), round(py)}
        Probes.send_mouse_move(px, details_option_centre(py, 2))
        Process.sleep(300)

        {:ok, shot} = screenshot("/tmp/spex26_priority_open.png")

        assert mostly_colour?(shot, @hover_fill, (px - 40)..(px + 40), details_band(py, 2)),
               "the Priority list did not open"

        Keyboard.chord(:key_esc)
        Process.sleep(400)

        assert AppReset.view().selected_uuid == todo.uuid,
               "Esc closed the details pane underneath the Priority list as well"

        Probes.click(px, details_option_centre(py, 2))
        Process.sleep(400)

        assert AppReset.todo!(todo.title).meta == todo.meta,
               "a click where a priority was still chose it after Esc"

        {:ok, context}
      end

      then_ "the next Esc is the usual Back", context do
        Keyboard.chord(:key_esc)

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end),
               "with no list open, Esc no longer closed the details pane"

        {:ok, context}
      end
    end

    # B-012 in the New TODO dialog, where the root's Back took the dialog
    # and the typed draft with it.
    scenario "Esc closes the New TODO dialog's lists, and keeps the draft" do
      when_ "a title is typed, Priority is opened, and Esc is pressed", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)
        Keyboard.type("Esc kept this draft")
        Process.sleep(300)

        Probes.click_element("dialog_priority_select")
        # Only the dialog's ladder carries the "someday" hint.
        assert AppReset.wait_for_text?("P89 — someday"), "the Priority list did not open"
        Keyboard.chord(:key_esc)
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the list is closed and the dialog is still up", context do
        assert AppReset.wait_for_no_text?("P89 — someday"), "Esc did not close the Priority list"

        assert AppReset.view().dialog == :new_todo,
               "Esc closed the dialog, and its draft, underneath the Priority list"

        {:ok, context}
      end

      when_ "Status is opened and Esc is pressed", context do
        {x, y} = AppReset.click_element_at!(:dialog_status_select)
        {x, y} = {round(x), round(y)}
        # The dialog keeps its lists inside the panel, so this one opens up.
        Probes.send_mouse_move(x, upward_option_centre(y, 5, 3))
        Process.sleep(300)

        {:ok, shot} = screenshot("/tmp/spex26_dialog_status_open.png")

        assert mostly_colour?(shot, @hover_fill, (x - 50)..(x + 50), upward_band(y, 5, 3)),
               "the dialog's Status list did not open, or did not light Done under the pointer"

        Keyboard.chord(:key_esc)
        Process.sleep(400)
        {:ok, context}
      end

      then_ "Create makes the drafted TODO, with nothing chosen from either list", context do
        assert AppReset.view().dialog == :new_todo,
               "Esc closed the dialog underneath the Status list"

        Probes.click_element("create_todo")

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Esc kept this draft"))
               end),
               "the typed draft did not survive to Create"

        meta =
          case AppReset.todo!("Esc kept this draft").meta do
            [meta | _rest] when is_map(meta) -> meta
            meta when is_map(meta) -> meta
            _none -> %{}
          end

        assert Map.get(meta, "priority") in [nil, ""], "Esc on the Priority list chose a priority"
        assert Map.get(meta, "status") in [nil, ""], "Esc on the Status list chose a status"
        {:ok, context}
      end
    end

    # The way it went dead: any view snapshot released the capture and
    # forgot the open list without redrawing it. A status message clearing
    # four seconds after a create is the easiest one to land on purpose.
    scenario "a status message clearing under an open list" do
      when_ "a TODO is created and Sort is opened before its message clears", context do
        AppReset.reset_view!()
        Probes.click_element("new_todo")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(300)
        Keyboard.type("Status message probe")
        Process.sleep(300)
        Probes.click_element("create_todo")

        assert AppReset.wait_for_view(fn view ->
                 view.dialog == nil and view.status_message != nil
               end)

        {x, y} = AppReset.click_element_at!("sort_select")
        {x, y} = {round(x), round(y)}
        assert AppReset.wait_for_text?("Priority (low first)")

        assert AppReset.wait_for_view(fn view -> view.status_message == nil end, 8_000),
               "the status message never cleared"

        Process.sleep(300)
        sort_top = y + 16 + 1
        Probes.send_mouse_move(x, sort_top + 2 * @row_h + div(@row_h, 2))
        Process.sleep(400)

        {:ok, shot} = screenshot("/tmp/spex26_status_cleared.png")
        {:ok, Map.merge(context, %{shot: shot, x: x, sort_top: sort_top})}
      end

      then_ "the list still hovers, and the row beneath does not", context do
        band = (context.sort_top + 2 * @row_h + 6)..(context.sort_top + 3 * @row_h - 6)

        assert mostly_colour?(
                 context.shot,
                 @hover_fill,
                 (context.x - 90)..(context.x + 90),
                 band
               ),
               "the open list went dead when the status message cleared"

        refute colour_in_band?(context.shot, @row_hover_fill, 900..1400, band),
               "the row beneath the open list is hovered: the capture was dropped"

        {:ok, context}
      end

      then_ "clicking an option still chooses it", context do
        Probes.click(context.x, context.sort_top + 2 * @row_h + div(@row_h, 2))

        assert AppReset.wait_for_todos(fn todos -> todos.sort == :priority_low end),
               "the open list was drawn but no longer took clicks"

        assert AppReset.wait_for_no_text?("Title Z-A")
        {:ok, context}
      end
    end
  end

  defp option_centre(index), do: @list_top + index * @row_h + div(@row_h, 2)
  defp band(index), do: (@list_top + index * @row_h + 6)..(@list_top + (index + 1) * @row_h - 6)

  # The details pane's lists open one pixel below a control centred on `y`.
  defp details_option_centre(y, index), do: details_list_top(y) + index * @row_h + div(@row_h, 2)

  defp details_band(y, index),
    do:
      (details_list_top(y) + index * @row_h + 6)..(details_list_top(y) + (index + 1) * @row_h - 6)

  defp details_list_top(y), do: y + div(@row_h, 2) + 1

  # A list of `count` rows that opens upwards from a control centred on `y`.
  defp upward_option_centre(y, count, index),
    do: upward_list_top(y, count) + index * @row_h + div(@row_h, 2)

  defp upward_band(y, count, index),
    do:
      (upward_list_top(y, count) + index * @row_h + 6)..(upward_list_top(y, count) +
                                                           (index + 1) * @row_h - 6)

  defp upward_list_top(y, count), do: y - div(@row_h, 2) - 1 - count * @row_h

  # Two captures with settles: the first after a burst of drawing can come
  # back black, and the write itself has been seen to race an immediate
  # read — the same file decoded fine moments after a run in which the
  # in-run decode found none of the colours it plainly contains.
  defp screenshot(path), do: TodoMe.TestHelpers.Screenshot.take!(path, 400)

  # Antialiased option text passes through the hover colour on its way from
  # the glyph to the background, so a single matching pixel proves nothing
  # for a *positive* check. A lit option is mostly fill.
  defp mostly_colour?(path, {tr, tg, tb}, x_range, y_range) do
    {width, _height, channels, pixels} = Png.decode!(path)

    points = for y <- Enum.take_every(y_range, 3), x <- Enum.take_every(x_range, 6), do: {x, y}

    hits =
      Enum.count(points, fn {x, y} ->
        offset = (y * width + x) * channels
        <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
        abs(r - tr) < 5 and abs(g - tg) < 5 and abs(b - tb) < 5
      end)

    hits * 2 > length(points)
  end

  # A fill, not an edge: a band at least six lines tall, more than half the
  # sampled columns of each line matching (`Png.fill_bands/5`). At night an
  # option's hover fill is `card`, which glyph edges of the options at rest
  # pass through on their way from `surface` to the text: a lone matching
  # pixel is one of those.
  defp colour_in_band?(path, colour, x_range, y_range) do
    path
    |> Png.decode!()
    |> Png.fill_bands(colour, Enum.take_every(x_range, 20), y_range, tolerance: 5)
    |> Enum.any?()
  end
end
