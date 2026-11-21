defmodule TodoMe.ViewSwitchSpex do
  @moduledoc """
  The band's view switch (shell spec §2 item 1, §4, §7 item 2; T-95 part
  1b-1): a segmented control List · Board · Calendar in the View dropdown's
  old slot. A press on a segment changes the view store's mode; the keys
  (`tab`, `c`) still move between views. With a dialog up the scrim covers
  the band, so a press on a segment does nothing.

  Segments are pressed by their registered bounds (`press_element!`); the
  checks are the view store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias Calendex.Core.Grid
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp press!(segment, mode) do
    AppReset.press_element!(segment)

    assert AppReset.wait_for_view(&(&1.mode == mode)),
           "a press on #{segment} did not show #{mode}: #{inspect(AppReset.view().mode)}"
  end

  # Drawn, not only chosen: the next press closes the calendar, and a pane
  # closed while it is still starting logs Scenic's error (U-137).
  defp calendar_drawn! do
    today = AppReset.todos().today
    title = Grid.title(Grid.for_month(today, today))
    assert AppReset.wait_for_text?(title), "the calendar's month (#{title}) never drew"
  end

  # Who takes a press at `point` now: `{pid, id}` from the viewport's own hit
  # test.
  defp taker(point) do
    {:ok, viewport} = Scenic.ViewPort.info(:main_viewport)

    case Scenic.ViewPort.find_point(viewport, point) do
      {:ok, pid, id} -> {pid, id}
      _ -> nil
    end
  end

  # The dialog's scrim is drawn over the band when Board's point is no longer
  # Board's: the store says the dialog is up a moment before that (QA F-028).
  defp scrim_over!(point) do
    covered? =
      Enum.any?(1..50, fn _ ->
        match?({_, id} when id != :view_seg_kanban, taker(point)) or
          (Process.sleep(50) && false)
      end)

    assert covered?, "the dialog's scrim never covered Board: #{inspect(taker(point))}"
  end

  spex "The view switch",
    description: "each segment of the band's switch shows its view",
    tags: [:journey, :toolbar, :kanban, :calendar] do
    scenario "each segment, pressed by mouse" do
      given_ "the list, and the band reads List · Board · Calendar", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.mode == :list))
        assert AppReset.wait_for_text?("Board"), "the band has no Board segment"
        {:ok, context}
      end

      when_ "Board, then Calendar, then List are pressed", context do
        press!(:view_seg_kanban, :kanban)
        assert AppReset.wait_for_text_matching?(~r/^Untriaged  \d+$/), "no board column header"
        press!(:view_seg_calendar, :calendar)
        calendar_drawn!()
        press!(:view_seg_list, :list)
        {:ok, context}
      end

      then_ "the keys still move between views, and the switch follows them" do
        Keyboard.chord(:key_tab)
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        press!(:view_seg_list, :list)
        Keyboard.type("c")
        assert AppReset.wait_for_view(&(&1.mode == :calendar))
        calendar_drawn!()
        press!(:view_seg_kanban, :kanban)
        :ok
      end
    end

    scenario "with New TODO up, a press on a segment does nothing" do
      given_ "the list with New TODO open", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.mode == :list))
        board = AppReset.element_point!(:view_seg_kanban)
        AppReset.press_element!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo))
        scrim_over!(board)
        {:ok, Map.put(context, :board, board)}
      end

      when_ "the point where Board is drawn is pressed", context do
        {x, y} = context.board
        Probes.click(x, y)
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the list is still the view" do
        view = AppReset.view()
        assert view.mode == :list, "the press reached the band: #{inspect(view.mode)}"
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&(&1.dialog == nil or &1.dialog == :confirm_discard))
        :ok
      end
    end

    # The gap QA F-028 found under load: the store says New TODO is up, the
    # scrim is not drawn yet, and a press reaches Board. A machine's timing
    # can't be ordered, so the press is delivered to the band exactly as the
    # viewport delivers it there (`Scenic.ViewPort`'s `{:_input, …}` to the
    # pid its hit test found on Board before the dialog), after the store
    # has the dialog. Nothing in the band answers under a dialog.
    scenario "a press on Board that arrives before the scrim is drawn does nothing" do
      given_ "the list, Board's taker known, then New TODO up", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.mode == :list))
        {x, y} = board = AppReset.element_point!(:view_seg_kanban)
        assert {band, :view_seg_kanban} = taker(board), "Board is not what takes its press"
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo))
        {:ok, Map.merge(context, %{band: band, at: {x, y}})}
      end

      when_ "the band gets a press on Board", context do
        {x, y} = context.at
        press = {:btn_left, 1, [], {x, y}}

        send(
          context.band,
          {:_input, {:cursor_button, press}, {:cursor_button, press}, :view_seg_kanban}
        )

        Process.sleep(600)
        {:ok, context}
      end

      then_ "the list is still the view, and New TODO still up" do
        view = AppReset.view()
        assert view.mode == :list, "a press in the gap switched the view: #{inspect(view.mode)}"
        assert view.dialog == :new_todo, "the dialog went: #{inspect(view.dialog)}"
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&(&1.dialog == nil or &1.dialog == :confirm_discard))
        :ok
      end
    end
  end
end
