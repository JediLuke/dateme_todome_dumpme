defmodule TodoMe.QuitQuestionClosesPopupsSpex do
  @moduledoc """
  "Quit TodoMe?" is the only thing that answers while it is up.

  From QA F-019 (T-86, U-127): a popup left open when the window's × asked
  stayed live through the question's scrim. A press on the TODO menu's
  Delete row put up "Delete this TODO?" in the question's place, Delete
  focused, and a press on the pane's Status list wrote `in_progress` while
  the question was still up. The question now closes a menubar menu and
  the pane's lists as it opens: a press where a row was does nothing, the
  store is as it was, and the first Esc answers the question.

  The × is the real one (`qa/lib/xclose.py`, as spex 338), and the app's
  quit is pointed at `record_quit/1` for the run, so a quit is counted.
  The date pickers (T-86 part 2, QA F-024 / T-91): an open calendar closes
  as the question opens, and a closed picker no longer opens on a press
  through the scrim, so no press on a day or on Clear writes under the question.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @title "Write TodoMe spex"
  @in_progress_index 1
  @dated "Fix the leaking tap"

  @doc "The app's quit, for this run: counted, not done."
  def record_quit(status) do
    Application.put_env(:todo_me, :spex_quits, quits() ++ [status])
    :ok
  end

  # The 960×584 scenario shrinks the window; every other one runs at the
  # size the run started with.
  defp restore_size do
    case Application.get_env(:todo_me, :spex_339_size) do
      {width, height} -> ViewportResizer.resize(width, height)
      _unknown -> ViewportResizer.resize(1680, 1005)
    end
  end

  defp quits, do: Application.get_env(:todo_me, :spex_quits, [])

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    Application.put_env(:todo_me, :quit, {__MODULE__, :record_quit})
    Application.put_env(:todo_me, :spex_quits, [])
    Application.put_env(:todo_me, :spex_339_size, ViewportResizer.viewport_size())
    AppReset.reset!()

    on_exit(fn ->
      restore_size()
      Application.delete_env(:todo_me, :quit)
      Application.delete_env(:todo_me, :spex_quits)
      Application.delete_env(:todo_me, :spex_339_size)
    end)

    :ok
  end

  defp close_window! do
    display = System.get_env("DISPLAY") || flunk("no DISPLAY: the real × can't be sent")

    {out, status} =
      System.cmd("python3", ["-I", "qa/lib/xclose.py", display, "TodoMe (test)"],
        stderr_to_stdout: true
      )

    assert status == 0, "xclose failed: #{out}"
    Process.sleep(400)
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  # The stored due date as the memex holds it (the spex can't see `Core`):
  # nil once cleared.
  defp due_of(todo),
    do: todo.meta |> List.wrap() |> Enum.find_value(&(is_map(&1) && Map.get(&1, "due_date")))

  # A half-typed subtask under the open TODO: something unsaved, so the ×
  # asks, with nothing that holds the keyboard the way the editor does.
  defp half_typed_subtask!(title \\ @title) do
    AppReset.reset_view!()
    Application.put_env(:todo_me, :spex_quits, [])
    todo = AppReset.todo!(title)
    AppReset.click_todo!(title)
    assert AppReset.wait_for_on_screen?([:subtask_field]), "the pane is not drawn"
    Process.sleep(400)
    AppReset.focus_field!(:subtask_field)
    Keyboard.type("half a subtask")
    assert AppReset.wait_for_view(& &1.pane_unsaved?), "the half-typed subtask isn't unsaved"
    todo
  end

  defp asks! do
    assert AppReset.wait_for_view(&(&1.dialog == :confirm_quit)),
           "the × didn't ask: #{inspect(AppReset.view().dialog)}"

    assert AppReset.wait_for_text?("Quit TodoMe?"), "the question is not drawn"
    assert quits() == [], "it quit with a subtask half-typed"
  end

  defp esc_keeps_editing! do
    Keyboard.chord(:key_esc)

    assert AppReset.wait_for_view(&(&1.dialog == nil)),
           "the first Esc didn't answer the question: #{inspect(AppReset.view().dialog)}"

    assert quits() == []
  end

  defp row_bounds!(row_id, tries \\ 10) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    found =
      Enum.find_value(elements, fn element ->
        id = Map.get(element, "raw_id") || Map.get(element, :raw_id)
        if to_string(id) == row_id, do: Map.get(element, "bounds") || Map.get(element, :bounds)
      end)

    cond do
      found ->
        Map.new(~w(left top width height)a, fn key ->
          {key, Map.get(found, to_string(key)) || Map.get(found, key)}
        end)

      tries > 0 ->
        Process.sleep(150)
        row_bounds!(row_id, tries - 1)

      true ->
        flunk("menu row #{inspect(row_id)} is not registered: is its menu open?")
    end
  end

  spex "Quit TodoMe? closes a menubar menu under it",
    description: "the TODO menu's Delete row, pressed through the question",
    tags: [:shell, :close, :menubar] do
    scenario "the TODO menu's Delete row, pressed through the question, does nothing" do
      given_ "a half-typed subtask and the TODO menu open", context do
        todo = half_typed_subtask!()
        Probes.click_element("icon_menu_todo")
        Process.sleep(400)
        %{left: x, top: y, width: w, height: h} = row_bounds!("icon_menu_todo_menu_delete_todo")
        {:ok, Map.merge(context, %{todo: todo, row: {x + w / 2, y + h / 2}})}
      end

      when_ "the window is closed and the Delete row's place is pressed", context do
        close_window!()
        asks!()
        {x, y} = context.row
        Probes.click(x, y)
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the question is still the one up, and Esc answers it", context do
        view = AppReset.view()

        assert view.dialog == :confirm_quit,
               "a press on the hidden menu's row replaced the question: #{inspect(view.dialog)}"

        esc_keeps_editing!()
        assert stored(context.todo.uuid), "the TODO is gone"
        {:ok, context}
      end
    end
  end

  spex "Quit TodoMe? closes the pane's list under it",
    description: "the pane's Status list, pressed through the question",
    tags: [:shell, :close, :details] do
    scenario "the pane's Status list, pressed through the question, writes nothing" do
      given_ "a half-typed subtask and the Status list open", context do
        todo = half_typed_subtask!()
        point = AppReset.open_option_point!(:status_select, @in_progress_index)
        {:ok, Map.merge(context, %{todo: todo, point: point, status: stored(todo.uuid).status})}
      end

      when_ "the window is closed and In progress's place is pressed", context do
        close_window!()
        asks!()
        {x, y} = context.point
        Probes.click(x, y)
        Process.sleep(800)
        {:ok, context}
      end

      then_ "the status is as it was, the question still up, and Esc answers it", context do
        assert stored(context.todo.uuid).status == context.status,
               "a press through the question wrote #{inspect(stored(context.todo.uuid).status)}"

        assert AppReset.view().dialog == :confirm_quit, "the question went away"
        esc_keeps_editing!()
        assert stored(context.todo.uuid).status == context.status
        {:ok, context}
      end
    end
  end

  # The Due picker's origin, and a day in its calendar's first row: contrib
  # drops the calendar 240×286, 2 px under the 32 px button, the first day
  # cell's middle 24 px in and 104 px down from the button's corner
  # (`DatePicker.handle_dropdown_click/4`). A press on a day sets Due, so a
  # press that reached the hidden calendar would write. Since the title bar
  # went (T-95 part 2) the calendar's Clear lies under the question's panel,
  # its middle on "Quit anyway": the first row is above the panel, on the
  # scrim, at the sizes the run uses.
  defp due_points! do
    {x, y} = AppReset.click_element_at!(:due_date)
    Process.sleep(600)
    {{x, y}, first_day(x, y)}
  end

  defp first_day(x, y), do: {x + 24, y + 104}

  # The press is meant for the scrim: anything else under it (the panel, a
  # button) would answer for the question, not test it.
  defp on_scrim!({x, y} = point) do
    {:ok, viewport} = Scenic.ViewPort.info(:main_viewport)

    assert {:ok, _pid, :confirm_quit_scrim} = Scenic.ViewPort.find_point(viewport, {x, y}),
           "#{inspect(point)} is not on the question's scrim"
  end

  spex "Quit TodoMe? closes an open date picker under it",
    description: "the pane's Due calendar, a day pressed through the question",
    tags: [:shell, :close, :details, :dates] do
    scenario "a day in the Due calendar, pressed through the question, writes nothing" do
      given_ "a half-typed subtask and the Due calendar open", context do
        # Re-seeded: a red run of the other date scenario may have cleared it.
        AppReset.reset!()
        todo = half_typed_subtask!(@dated)
        assert due_of(stored(todo.uuid)), "the fixture's #{@dated} has no due date"
        {_origin, day} = due_points!()
        {:ok, Map.merge(context, %{todo: todo, day: day, due: due_of(stored(todo.uuid))})}
      end

      when_ "the window is closed and the day's place is pressed", context do
        close_window!()
        asks!()
        on_scrim!(context.day)
        {x, y} = context.day
        Probes.click(x, y)
        Process.sleep(800)
        {:ok, context}
      end

      then_ "the due date is kept, the question still up, and Esc answers it", context do
        assert due_of(stored(context.todo.uuid)) == context.due,
               "a press through the question wrote due #{inspect(due_of(stored(context.todo.uuid)))}"

        assert AppReset.view().dialog == :confirm_quit, "the question went away"
        esc_keeps_editing!()
        assert due_of(stored(context.todo.uuid)) == context.due
        {:ok, context}
      end
    end
  end

  spex "Quit TodoMe?'s scrim keeps a press off a closed date picker",
    description: "QA F-024 / T-91: the Due field pressed through the scrim, then a day",
    tags: [:shell, :close, :details, :dates] do
    scenario "a press on the scrim over the Due field opens nothing, and a day's place writes nothing" do
      given_ "a half-typed subtask, no popup open, and the question up", context do
        # Re-seeded: a red run of the other date scenario may have cleared it.
        AppReset.reset!()
        todo = half_typed_subtask!(@dated)
        due = due_of(stored(todo.uuid))
        assert due, "the fixture's #{@dated} has no due date"
        {x, y} = AppReset.click_element_at!(:due_date)
        # That press opened the calendar to learn where it is; Esc shuts it,
        # and the half-typed subtask is still there to make the × ask.
        Process.sleep(500)
        Keyboard.chord(:key_esc)
        Process.sleep(500)
        close_window!()
        asks!()

        {:ok,
         Map.merge(context, %{
           todo: todo,
           due: due,
           field: {x + 20, y + 16},
           day: first_day(x, y)
         })}
      end

      when_ "the Due field's place is pressed, then a day's", context do
        on_scrim!(context.field)
        on_scrim!(context.day)
        {x, y} = context.field
        Probes.click(x, y)
        Process.sleep(600)
        {dx, dy} = context.day
        Probes.click(dx, dy)
        Process.sleep(800)
        {:ok, context}
      end

      then_ "the due date is kept, the question still up, and Esc answers it", context do
        assert due_of(stored(context.todo.uuid)) == context.due,
               "a press through the scrim wrote due #{inspect(due_of(stored(context.todo.uuid)))}"

        assert AppReset.view().dialog == :confirm_quit,
               "the question went away: #{inspect(AppReset.view().dialog)}"

        esc_keeps_editing!()
        assert due_of(stored(context.todo.uuid)) == context.due
        {:ok, context}
      end
    end
  end

  # U-127 item 4 / T-90 (QA F-023): in a window too short for Subtasks the
  # half-typed subtask's field is parked off-screen. Keep editing gave the
  # keyboard back to it anyway, so the next letters went in unseen.
  spex "Keep editing never gives the keyboard to a field that isn't drawn",
    description: "960×584, a parked half-typed subtask, the Status list open at the ×",
    tags: [:shell, :close, :details, :resize] do
    scenario "after Esc the keyboard stays out of the hidden subtask field, and its text is kept" do
      given_ "a half-typed subtask, the window shrunk until it is parked, the Status list open",
             context do
        todo = half_typed_subtask!()
        # 584 tall: the content 960×640 had under the title bar (T-95 part 2).
        # At 640 now only History is hidden and the subtask field is drawn.
        ViewportResizer.resize(960, 584)
        Process.sleep(900)

        assert AppReset.wait_for_text?("subtasks hidden: window too short"),
               "the subtasks aren't hidden at 960×584"

        AppReset.open_option_point!(:status_select, @in_progress_index)
        {:ok, Map.merge(context, %{todo: todo, count: length(AppReset.todos().all)})}
      end

      when_ "the window is closed and Esc keeps editing", context do
        close_window!()
        asks!()
        esc_keeps_editing!()
        # The pane hands a field back a moment after the dialog goes.
        Process.sleep(1_200)
        {:ok, context}
      end

      then_ "the keyboard is not in the parked field, and the half-typed text is kept",
            context do
        try do
          view = AppReset.view()

          assert view.focus not in [:subtask, :parent_pick, :blocker_pick],
                 "Keep editing put the keyboard into a field that isn't drawn: #{inspect(view.focus)}"

          assert view.pane_unsaved?, "the half-typed subtask was thrown away"
          assert length(AppReset.todos().all) == context.count, "a subtask was stored"
        after
          restore_size()
        end

        {:ok, context}
      end
    end
  end
end
