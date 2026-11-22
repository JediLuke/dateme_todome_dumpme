defmodule TodoMe.DialogPressKeepsPaneFieldSpex do
  @moduledoc """
  A press on New TODO's Create or Cancel belongs to the button alone.

  From QA F-032 (T-123, U-145; F-018 / T-85 before it): at 960×640 with a
  TODO open in the pane, New TODO's foot lies over the pane's "+ add a
  subtask…". A real press on Create created the TODO **and** focused that
  field, because a `ScenicWidgets.TextField` requested every press and took
  any inside its frame, whatever was drawn over it; the next letters and an
  Enter filed a subtask nobody asked for under the TODO in the pane. The
  field now takes only a press the hit test gives it (contrib
  `hit_test_press: true`), so the button keeps its press: focus is not the
  pane's, and letters + Enter typed after it file nothing.

  The stored TODOs are the assert: no new TODO beyond the one created, and
  the TODO in the pane has no subtask.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @open "Fix the leaking tap"
  # The subtask field's own size (`todo_details_pane.ex`, 240 × control_h): the press point
  # must lie over it, or the scenario proves nothing.
  @subtask_width 240
  @subtask_height 32
  # The editor's Tags field (`todo_details_pane.ex`, 170 × control_h) and the
  # TODO the T-124 scenario edits; nothing else here uses it.
  @edited "Old idea"
  @tags_width 170
  @tags_height 32

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    size = ViewportResizer.viewport_size()
    Application.put_env(:todo_me, :quit, {__MODULE__, :record_quit})
    Application.put_env(:todo_me, :spex_quits, [])
    AppReset.reset!()

    on_exit(fn ->
      {width, height} = size
      ViewportResizer.resize(width, height)
      Application.delete_env(:todo_me, :quit)
      Application.delete_env(:todo_me, :spex_quits)
    end)

    :ok
  end

  @doc "The app's quit, for this run: counted, not done."
  def record_quit(status) do
    Application.put_env(:todo_me, :spex_quits, quits() ++ [status])
    :ok
  end

  defp quits, do: Application.get_env(:todo_me, :spex_quits, [])

  defp close_window! do
    display = System.get_env("DISPLAY") || flunk("no DISPLAY: the real × can't be sent")

    {out, status} =
      System.cmd("python3", ["-I", "qa/lib/xclose.py", display, "TodoMe (test)"],
        stderr_to_stdout: true
      )

    assert status == 0, "xclose failed: #{out}"
    Process.sleep(400)
  end

  # The subtask field's window rect. Its origin is pane-local; the pane's
  # corner comes from two of its shapes (spex 346): the × sits 12 below its
  # top, the tick 20 in.
  defp subtask_field_at! do
    {lx, ly} = AppReset.element_origin!(:subtask_field)
    {_x, close_top, _w, _h} = AppReset.element_rect!(:close_details)
    {tick_left, _y, _w2, _h2} = AppReset.element_rect!(:complete_todo)
    {tick_left - 20 + lx, close_top - 12 + ly}
  end

  # The editor's Tags field's window rect. The editor draws neither the ×
  # nor the tick, so its corner is the editor's own panel, a pressable rect
  # the size of the pane drawn at its origin (T-130: the × and tick rows the
  # semantic table still held were view mode's, left behind).
  defp tags_field_at! do
    {lx, ly} = AppReset.element_origin!(:tag_editor)
    {pane_left, pane_top, _w, _h} = AppReset.element_rect!(:editor_panel)
    {pane_left + lx, pane_top + ly}
  end

  # Esc parks the draft, but with similar titles listed the first Esc only
  # hides them (`new_todo_dialog.ex`, U-003): press until the dialog closes.
  defp park_draft!(tries \\ 3) do
    Keyboard.chord(:key_esc)

    cond do
      AppReset.wait_for_view(&(&1.dialog == nil and &1.new_todo_unsaved?), 1_000) -> :ok
      tries > 1 -> park_draft!(tries - 1)
      true -> flunk("the draft was not parked: #{inspect(AppReset.view())}")
    end
  end

  defp children_of(uuid) do
    AppReset.todos().all
    |> Enum.filter(fn todo ->
      todo.links
      |> List.wrap()
      |> Enum.any?(&(Map.get(&1, :uuid) == uuid or Map.get(&1, "uuid") == uuid))
    end)
  end

  # The pane open on @open at 960×640 and New TODO up with a title typed;
  # the button's centre checked to lie over the pane's subtask field.
  defp dialog_over_pane!(button, title) do
    AppReset.reset_view!()
    ViewportResizer.resize(960, 640)
    Process.sleep(600)
    open = AppReset.todo!(@open)
    AppReset.click_todo!(@open)
    assert AppReset.wait_for_on_screen?([:subtask_field]), "the pane is not drawn"
    Process.sleep(400)
    {fx, fy} = subtask_field_at!()

    Keyboard.type("n")
    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
    Process.sleep(600)
    Keyboard.type(title)
    {bx, by} = AppReset.element_point!(button)

    assert bx >= fx and bx <= fx + @subtask_width and by >= fy and by <= fy + @subtask_height,
           "#{inspect(button)} at #{inspect({bx, by})} is not over the subtask field " <>
             "at #{inspect({fx, fy})}: the layout moved and this proves nothing"

    %{open: open, before: length(AppReset.todos().all)}
  end

  defp nothing_filed!(context, expected_count) do
    Keyboard.type("pq")
    Keyboard.chord(:key_enter)
    Process.sleep(800)

    assert children_of(context.open.uuid) == [],
           "letters + Enter filed a subtask under the TODO in the pane: " <>
             inspect(Enum.map(children_of(context.open.uuid), & &1.title))

    assert length(AppReset.todos().all) == expected_count,
           "the store holds #{length(AppReset.todos().all)} TODOs, expected #{expected_count}"
  end

  spex "New TODO's Create, pressed over the pane's subtask field, only creates",
    description: "960×640, a TODO open in the pane",
    tags: [:new_todo, :details, :resize] do
    scenario "a press on Create creates the TODO and gives the pane no focus" do
      given_ "the pane open and New TODO over it with a title typed", context do
        {:ok, Map.merge(context, dialog_over_pane!(:create_todo, "Zed via create"))}
      end

      when_ "Create is pressed", context do
        AppReset.press_element!(:create_todo)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Zed via create"))
               end),
               "Create did not create"

        Process.sleep(400)
        {:ok, context}
      end

      then_ "focus is on no pane field, and letters + Enter file nothing", context do
        view = AppReset.view()
        assert view.dialog == nil, "the dialog is still up: #{inspect(view.dialog)}"

        refute view.focus in [:subtask, :parent_pick, :blocker_pick],
               "the press on Create also focused the pane's #{inspect(view.focus)}"

        nothing_filed!(context, context.before + 1)
        {:ok, context}
      end
    end
  end

  spex "New TODO's Cancel, pressed over the pane's subtask field, only cancels",
    description: "960×640, a TODO open in the pane",
    tags: [:new_todo, :details, :resize] do
    scenario "a press on Cancel closes the dialog and gives the pane no focus" do
      given_ "the pane open and New TODO over it with a title typed", context do
        {:ok, Map.merge(context, dialog_over_pane!(:cancel_todo, "Zed via cancel"))}
      end

      when_ "Cancel is pressed", context do
        AppReset.press_element!(:cancel_todo)
        assert AppReset.wait_for_view(&(&1.dialog == nil)), "Cancel did not close the dialog"
        Process.sleep(400)
        {:ok, context}
      end

      then_ "focus is on no pane field, and letters + Enter file nothing", context do
        view = AppReset.view()

        refute view.focus in [:subtask, :parent_pick, :blocker_pick],
               "the press on Cancel also focused the pane's #{inspect(view.focus)}"

        nothing_filed!(context, context.before)
        {:ok, context}
      end
    end
  end

  spex "Under Quit TodoMe?, a press over the pane's subtask field writes nothing",
    description: "1680×1005, a New TODO draft parked, the × asks (QA F-031, T-122)",
    tags: [:shell, :close, :details] do
    scenario "a press on the scrim over + add a subtask…, then letters and Enter" do
      given_ "the pane open, a New TODO draft parked, and the × asking", context do
        AppReset.reset_view!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(600)
        Application.put_env(:todo_me, :spex_quits, [])
        open = AppReset.todo!(@open)
        AppReset.click_todo!(@open)
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the pane is not drawn"
        Process.sleep(400)

        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
        Process.sleep(600)
        Keyboard.type("Kumquat parcel")
        assert AppReset.wait_for_text?("Kumquat parcel"), "the title was not typed"
        Process.sleep(300)
        park_draft!()

        close_window!()

        assert AppReset.wait_for_view(&(&1.dialog == :confirm_quit)),
               "the × didn't ask: #{inspect(AppReset.view().dialog)}"

        assert AppReset.wait_for_text?("Quit TodoMe?"), "the question is not drawn"
        Process.sleep(400)

        {fx, fy} = subtask_field_at!()
        point = {fx + 120, fy + 16}
        {:ok, viewport} = Scenic.ViewPort.info(:main_viewport)

        assert {:ok, _pid, :confirm_quit_scrim} = Scenic.ViewPort.find_point(viewport, point),
               "#{inspect(point)} is not on the question's scrim"

        {:ok,
         Map.merge(context, %{open: open, point: point, before: length(AppReset.todos().all)})}
      end

      when_ "the scrim over the field is pressed and qz typed", context do
        {x, y} = context.point
        ScenicMcp.Probes.click(x, y)
        Process.sleep(600)
        Keyboard.type("qz")
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the field has no focus, the question stays, and Enter stores nothing", context do
        view = AppReset.view()
        refute view.focus == :subtask, "the press through the question focused the subtask field"
        assert view.dialog == :confirm_quit, "the question went away: #{inspect(view.dialog)}"

        Keyboard.chord(:key_enter)
        Process.sleep(800)

        assert children_of(context.open.uuid) == [],
               "a subtask was stored behind the question: " <>
                 inspect(Enum.map(children_of(context.open.uuid), & &1.title))

        assert length(AppReset.todos().all) == context.before

        if AppReset.view().dialog == :confirm_quit, do: Keyboard.chord(:key_esc)
        {:ok, context}
      end
    end
  end

  spex "Under Quit TodoMe?, Keep editing pressed over the editor's Tags only keeps editing",
    description: "960×640, the details editor open with an unsaved title (QA F-033, T-124)",
    tags: [:shell, :close, :details, :resize] do
    scenario "a press on Keep editing where it lies over Tags, letters, Save" do
      given_ "the editor open on a TODO with letters typed into its title, and the × asking",
             context do
        AppReset.reset_view!()
        ViewportResizer.resize(960, 640)
        Process.sleep(600)
        Application.put_env(:todo_me, :spex_quits, [])
        todo = AppReset.todo!(@edited)
        AppReset.click_todo!(@edited)
        assert AppReset.wait_for_on_screen?([:edit_todo]), "the pane is not drawn"
        Process.sleep(400)
        AppReset.press_element!(:edit_todo)
        assert AppReset.wait_for_on_screen?([:tag_editor]), "Edit did not open the editor"
        Process.sleep(400)
        Keyboard.type(" zz")
        assert AppReset.wait_for_text?("#{@edited} zz"), "the title did not take the letters"
        Process.sleep(300)

        close_window!()

        assert AppReset.wait_for_view(&(&1.dialog == :confirm_quit)),
               "the × didn't ask: #{inspect(AppReset.view().dialog)}"

        assert AppReset.wait_for_text?("Quit TodoMe?"), "the question is not drawn"
        Process.sleep(400)

        # Keep editing's window rect against the Tags field's (pane-local
        # origin + the pane's corner, its frame 170 × control_h): press where
        # they overlap, and check the question is what is drawn there.
        {kx, ky, kw, kh} = AppReset.element_rect!(:confirm_quit_keep)
        {tx, ty} = tags_field_at!()
        left = max(kx, tx)
        right = min(kx + kw, tx + @tags_width)
        top = max(ky, ty)
        bottom = min(ky + kh, ty + @tags_height)

        assert left < right and top < bottom,
               "Keep editing at #{inspect({kx, ky, kw, kh})} does not lie over Tags at " <>
                 "#{inspect({tx, ty})}: the layout moved and this proves nothing"

        point = {round((left + right) / 2), round((top + bottom) / 2)}
        {:ok, viewport} = Scenic.ViewPort.info(:main_viewport)

        assert {:ok, _pid, :confirm_quit_keep} = Scenic.ViewPort.find_point(viewport, point),
               "#{inspect(point)} is not on Keep editing"

        {:ok, Map.merge(context, %{todo: todo, point: point})}
      end

      when_ "Keep editing is pressed there, QR typed and Save pressed", context do
        {x, y} = context.point
        ScenicMcp.Probes.click(x, y)
        assert AppReset.wait_for_view(&(&1.dialog == nil)), "Keep editing did not answer"
        Process.sleep(600)
        Keyboard.type("QR")
        Process.sleep(400)
        AppReset.press_element!(:save_todo)
        Process.sleep(800)
        {:ok, context}
      end

      then_ "the letters are in the title and the stored tags are unchanged", context do
        stored = Enum.find(AppReset.todos().all, &(&1.uuid == context.todo.uuid))
        assert stored, "the edited TODO is gone from the store"

        assert stored.tags == context.todo.tags,
               "the press on Keep editing gave the keyboard to Tags: stored tags " <>
                 "#{inspect(stored.tags)}, were #{inspect(context.todo.tags)}"

        assert stored.title == "#{@edited} zzQR",
               "the letters after Keep editing did not reach the title: #{inspect(stored.title)}"

        assert quits() == []
        {:ok, context}
      end
    end
  end
end
