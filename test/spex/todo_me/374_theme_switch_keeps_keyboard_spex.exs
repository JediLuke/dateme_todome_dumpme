defmodule TodoMe.ThemeSwitchKeepsKeyboardSpex do
  @moduledoc """
  A Day / Night switch keeps the keyboard's place (T-179, QA F-051; shell
  spec §4, §7 item 11). T-177 part 2 carried the pane's typed text across
  the switch's rebuild, but no field had the keyboard afterwards: typing
  went nowhere, Ctrl+S did nothing, and Esc, which the pane handles itself,
  threw the carried edit away. The field that had the keyboard when ⋯ was
  pressed must have it again, so the next keys land in it.

  By mouse and keyboard, as Luke works: a press on the row, a press in the
  field, typing, ⋯, Day, then more typing with **no** press on the field,
  and Ctrl+S or Enter. The checks are the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @title "Write TodoMe spex"
  @subtask "carried subtask 374"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    ViewportResizer.resize(1680, 1005)
    Process.sleep(900)
    on_exit(fn -> ViewStore.set_theme(:night) end)
    :ok
  end

  spex "A theme switch keeps the keyboard where it was",
    description: "after Day / Night the field typed in still takes the keys (T-179)",
    tags: [:menubar, :mouse, :theme, :edit, :subtask, :keyboard] do
    scenario "the title editor keeps the keyboard: more typing and Ctrl+S store it" do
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
        Keyboard.type(" NOW")

        assert AppReset.wait_for_view(& &1.pane_unsaved?),
               "the pane never reported the edit unsaved"

        {:ok, Map.merge(context, %{uuid: todo.uuid, count: length(AppReset.todos().all)})}
      end

      when_ "⋯ → Day, then \" 2\" typed and Ctrl+S, with no press on the field", context do
        switch_to!(:day)
        Keyboard.type(" 2")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the stored title ends \"NOW 2\" and nothing went missing", context do
        assert AppReset.wait_for_todos(
                 fn snap ->
                   length(snap.all) == context.count and
                     Enum.find(snap.all, &(&1.uuid == context.uuid)).title == @title <> " NOW 2"
                 end,
                 5_000
               ),
               "the keys after the switch did not reach the title: stored " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title) <>
                 ", view " <>
                 inspect(Map.take(AppReset.view(), [:editing?, :pane_unsaved?, :focus]))

        reset_at_night!()
        {:ok, context}
      end
    end

    scenario "the subtask field keeps the keyboard: more typing and Enter file it" do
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

      when_ "⋯ → Day, then \" more\" typed and Enter, with no press on the field", context do
        switch_to!(:day)
        Keyboard.type(" more")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the subtask is filed with the whole text and nothing went missing", context do
        assert AppReset.wait_for_todos(
                 &(length(&1.all) == context.count + 1 and
                     Enum.any?(&1.all, fn todo -> todo.title == @subtask <> " more" end)),
                 5_000
               ),
               "the keys after the switch did not reach the subtask field: " <>
                 inspect(Map.take(AppReset.view(), [:pane_unsaved?, :focus, :selected_uuid]))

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
