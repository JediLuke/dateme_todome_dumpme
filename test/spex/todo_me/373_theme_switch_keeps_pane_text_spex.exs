defmodule TodoMe.ThemeSwitchKeepsPaneTextSpex do
  @moduledoc """
  A Day / Night switch changes colour only (T-177 part 2, QA F-050 repro B;
  shell spec §4, §7 item 11). The switch rebuilds every layer, and the
  details pane's fields lived only in the pane: a half-typed subtask, or an
  unsaved edit in the editor, was gone after Day, with `pane_unsaved?` false
  and nothing asked. The text must come back in its field after the switch,
  and Enter or Save must store it (D8: typed text is never lost).

  By mouse, as Luke works: a press on the row, a press in the field, typing,
  ⋯, Day (or Night), and Save. The checks are the view snapshot, the screen
  for the text in its field, and the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @title "Write TodoMe spex"
  @subtask "carried subtask 373"
  @edit " EDITED-373"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    ViewportResizer.resize(1680, 1005)
    Process.sleep(900)
    on_exit(fn -> ViewStore.set_theme(:night) end)
    :ok
  end

  spex "A theme switch keeps the details pane's typed text",
    description: "a half-typed subtask and an unsaved edit survive Day / Night (T-177 part 2)",
    tags: [:menubar, :mouse, :theme, :edit, :subtask] do
    scenario "a half-typed subtask survives Day, and Enter files it" do
      given_ "night, the TODO open, and a subtask half-typed under it", context do
        reset_at_night!()
        todo = AppReset.todo!(@title)
        AppReset.click_todo!(@title)
        assert AppReset.wait_for_on_screen?([:subtask_field]), "the pane is not drawn"
        Process.sleep(300)
        AppReset.focus_field!(:subtask_field)
        Keyboard.type(@subtask)

        assert AppReset.wait_for_view(& &1.pane_unsaved?),
               "the half-typed subtask isn't unsaved"

        {:ok, Map.merge(context, %{uuid: todo.uuid, count: length(AppReset.todos().all)})}
      end

      when_ "⋯ opens the menu and Day is pressed", context do
        switch_to!(:day)
        {:ok, context}
      end

      then_ "the subtask is still in its field, and Enter files it under the TODO", context do
        view = AppReset.view()
        assert view.selected_uuid == context.uuid, "the switch closed the TODO"

        assert AppReset.wait_for_view(& &1.pane_unsaved?),
               "the switch threw the half-typed subtask away: pane_unsaved? is false"

        assert AppReset.wait_for_text?(@subtask), "the subtask field does not show the text"

        AppReset.focus_field!(:subtask_field)
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(
                 &(length(&1.all) == context.count + 1 and
                     Enum.any?(&1.all, fn todo -> todo.title == @subtask end)),
                 5_000
               ),
               "Enter did not file the carried subtask, or a TODO went missing"

        reset_at_night!()
        {:ok, context}
      end
    end

    scenario "an unsaved edit survives Day, and Save stores it" do
      given_ "night, and the open TODO's title edited in the editor", context do
        reset_at_night!()
        todo = AppReset.todo!(@title)
        AppReset.click_todo!(@title)
        Process.sleep(600)
        AppReset.press_element!(:edit_todo)
        assert AppReset.wait_for_view(& &1.editing?), "Edit did not open the editor"
        Process.sleep(500)
        AppReset.focus_field!(:title_editor)
        Keyboard.chord(:key_end)
        Keyboard.type(@edit)

        assert AppReset.wait_for_view(& &1.pane_unsaved?),
               "the pane never reported the edit unsaved"

        {:ok, Map.merge(context, %{uuid: todo.uuid, count: length(AppReset.todos().all)})}
      end

      when_ "⋯ opens the menu and Day is pressed", context do
        switch_to!(:day)
        {:ok, context}
      end

      then_ "the editor is still open with the edit, and Save stores it", context do
        assert AppReset.wait_for_view(&(&1.editing? and &1.pane_unsaved?)),
               "the switch threw the edit away: #{inspect(Map.take(AppReset.view(), [:editing?, :pane_unsaved?]))}"

        assert AppReset.wait_for_text?(@title <> @edit), "the title field does not show the edit"

        Process.sleep(300)
        AppReset.press_element!(:save_todo)

        assert AppReset.wait_for_todos(
                 fn snap ->
                   length(snap.all) == context.count and
                     Enum.find(snap.all, &(&1.uuid == context.uuid)).title == @title <> @edit
                 end,
                 5_000
               ),
               "Save did not store the carried edit, or a TODO went missing"

        reset_at_night!()
        {:ok, context}
      end
    end
  end

  defp reset_at_night! do
    AppReset.reset!()
    AppReset.reset_view!()
    assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"
    # The reset rebuilds the layers; let it settle before the first press.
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
