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
  The date pickers are not covered yet (T-86's next slice).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Write TodoMe spex"
  @in_progress_index 1

  @doc "The app's quit, for this run: counted, not done."
  def record_quit(status) do
    Application.put_env(:todo_me, :spex_quits, quits() ++ [status])
    :ok
  end

  defp quits, do: Application.get_env(:todo_me, :spex_quits, [])

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    Application.put_env(:todo_me, :quit, {__MODULE__, :record_quit})
    Application.put_env(:todo_me, :spex_quits, [])
    AppReset.reset!()

    on_exit(fn ->
      Application.delete_env(:todo_me, :quit)
      Application.delete_env(:todo_me, :spex_quits)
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

  # A half-typed subtask under the open TODO: something unsaved, so the ×
  # asks, with nothing that holds the keyboard the way the editor does.
  defp half_typed_subtask! do
    AppReset.reset_view!()
    Application.put_env(:todo_me, :spex_quits, [])
    todo = AppReset.todo!(@title)
    AppReset.click_todo!(@title)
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
end
