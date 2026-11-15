defmodule TodoMe.QaDialogAndDatesSpex do
  @moduledoc """
  The written-down version of the 2026-08-30 hand-QA session.

  Every step here was first performed live against the running app — press,
  click, screenshot, look — and each scenario exists because doing so found a
  defect no existing spex could see:

  * Clicking the New TODO dialog's **description box closed the whole
    dialog**. The scrim runs under the panel and `ModalShell.panel/4` puts no
    `input:` on the panel, so the press fell through to the scrim. No spex
    caught it because every spex reached the description by tabbing or not at
    all — none *clicked* it.
  * The details pane's **date pickers were drawn at the bottom of the
    z-order** (a leftover from the days when graph position was thought to
    key a child), so an open calendar rendered behind the description box —
    and for a while the pickers were not drawn in the viewer at all. No spex
    ever opened the calendar, let alone clicked a day in it.
  * Reopening the dialog made the **cursor blink faster each time**: Scenic's
    default for `{:_update_, ...}` on a component with no `handle_update/3`
    is to re-run `init` on the live scene, and TextField's init starts a
    blink timer without cancelling the old one. Fixed by giving TextField a
    `handle_update/3` (patched in deps, needs upstreaming). Blink rate is not
    assertable from here, but scenario 1 reopens the dialog and types again,
    which fails loudly if re-init ever starts eating state again.

  The assertions click **real screen points** computed from the same layout
  tables the app draws with, because ids alone cannot prove z-order: an
  element stays in the semantic table even when something else is drawn on
  top of it. A click that lands and *acts* is the only honest proof the thing
  was clickable.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @panel {560, 556}
  @desc_offset_y 168
  @desc_height 96

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "Dialog clicks and calendar dates",
    description: "the QA session that found three defects, as a regression net",
    tags: [:journey, :dialog, :dates] do
    scenario "clicking into the description box and typing" do
      when_ "the dialog is opened, a title typed, and the description box clicked", context do
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)

        Keyboard.type("Clicked description")
        Process.sleep(500)

        {x, y} = description_box_centre()
        Probes.click(x, y)
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the dialog is still open — the click did not fall through to the scrim" do
        assert AppReset.view().dialog == :new_todo,
               "clicking inside the panel dismissed the dialog: the press fell " <>
                 "through to the scrim underneath"

        :ok
      end

      when_ "a description is typed and the TODO created", context do
        Keyboard.type("the click focused this box")
        Process.sleep(500)
        Probes.click_element("create_todo")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the record carries both the title and the clicked-in description" do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, fn todo ->
                   todo.title == "Clicked description" and
                     todo.data == "the click focused this box"
                 end)
               end),
               "the description text never reached the record"

        :ok
      end

      then_ "reopening the dialog still works and still takes text" do
        # The re-init bug's visible symptom was the blink; its dangerous one
        # was init re-running on a live component. Reopen and type: if update
        # ever re-inits again, the field resets mid-flight and this fails.
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)

        Keyboard.type("second opening")
        Process.sleep(500)
        assert AppReset.wait_for_text?("second opening")

        Probes.send_keys("escape", [])
        Process.sleep(500)
        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end)
        :ok
      end

      then_ "a click genuinely outside the panel still dismisses" do
        Keyboard.type("n")
        Process.sleep(900)
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)

        # Far corner: inside the scrim, outside the panel.
        Probes.click(30, 200)
        Process.sleep(600)

        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end),
               "the panel guard on the scrim broke click-outside-to-dismiss"

        :ok
      end
    end

    scenario "picking a due date from the calendar" do
      when_ "a TODO is opened and the due-date calendar dropped down", context do
        AppReset.reset_view!()
        todo = AppReset.todo!("Write TodoMe spex")
        AppReset.click_todo!(todo.title)
        Process.sleep(700)

        {x, y} = AppReset.click_element_at!(:due_date)
        Process.sleep(600)
        {:ok, context |> Map.put(:uuid, todo.uuid) |> Map.put(:control, {x, y})}
      end

      then_ "clicking today's cell sets the due date — proving the calendar is on top",
            context do
        # The cell's position is computed from DatePicker's own layout tables
        # (240x260 dropdown, 35px header + 20, 30px cells + 2 spacing, grid
        # inset 10, opening 2px below the control). If anything — the
        # description box, the timeline — were drawn over the calendar, this
        # click would hit that instead and no date would be stored.
        today = Date.utc_today()
        {x, y} = day_cell_point(context.control, today)

        Probes.click(x, y)

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && due_date_of(todo) == today
               end),
               "clicked today's calendar cell and no due date reached the store — " <>
                 "either the calendar is rendering behind something or the click " <>
                 "arithmetic has drifted from DatePicker's layout"

        {:ok, Map.put(context, :due, today)}
      end

      then_ "the pane shows the date it stored", context do
        # Not "Due": that is the date tile's label, on screen with no date at
        # all (QA B-124). The picker control spells the date it holds.
        label = Calendar.strftime(context.due, "%b %d, %Y")

        assert AppReset.wait_for_text?(label),
               "the Due control doesn't show #{label}, the date it stored"

        {:ok, context}
      end
    end
  end

  # ── geometry, from the same tables the app draws with ─────────────────────

  defp viewport_size do
    {:ok, %Scenic.ViewPort{size: size}} = Scenic.ViewPort.info(:main_viewport)
    size
  end

  defp description_box_centre do
    {width, height} = viewport_size()
    {panel_w, panel_h} = @panel
    bounds_x = (width - panel_w) / 2
    bounds_y = (height - panel_h) / 2
    pad = 24

    {bounds_x + pad + (panel_w - pad * 2) / 2, bounds_y + @desc_offset_y + @desc_height / 2}
  end

  # DatePicker's grid: dropdown at control_top_left + {0, control_h + 2};
  # cells 30px + 2 spacing, grid inset {10, header 35 + 20}. Sunday-first.
  defp day_cell_point({control_x, control_y}, date) do
    # `click_element(:due_date)` reports the picker's ORIGIN, not its centre:
    # the semantic entry for a component registers its translate point with
    # zero size. Verified against a hand-measured click — Aug 15 2026 lands
    # at origin + {10 + 6*32 + 15, 34 + 55 + 2*32 + 15}.
    control_top_left_x = control_x
    control_top_left_y = control_y

    first = Date.beginning_of_month(date)
    # Date.day_of_week: Monday = 1 .. Sunday = 7; the grid is Sunday-first.
    first_col = rem(Date.day_of_week(first), 7)
    index = first_col + date.day - 1
    row = div(index, 7)
    col = rem(index, 7)

    x = control_top_left_x + 10 + col * 32 + 15
    y = control_top_left_y + 32 + 2 + 35 + 20 + row * 32 + 15
    {x, y}
  end

  # `Memelex.My.TODOs.set_due_date/2` stores a `%Date{}`; a reload from
  # SQLite gives it back as an ISO string. The snapshot right after the write
  # holds whichever came last, so both spellings are the same date here.
  defp due_date_of(%{meta: [meta | _rest]}) when is_map(meta) do
    case Map.get(meta, "due_date") do
      %Date{} = date ->
        date

      iso when is_binary(iso) ->
        case Date.from_iso8601(iso) do
          {:ok, date} -> date
          _ -> nil
        end

      _ ->
        nil
    end
  end

  defp due_date_of(_todo), do: nil
end
