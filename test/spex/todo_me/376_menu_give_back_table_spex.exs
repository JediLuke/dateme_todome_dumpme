defmodule TodoMe.MenuGiveBackTableSpex do
  @moduledoc """
  The ⋯ menu's give-back, walked as a table: every way the menu closes
  without sending the keyboard elsewhere, for every field that can hold it
  (shell spec §4, §7 item 12; T-182, T-183, QA F-053, F-054, U-162).

  A press on the toolbar band's bare background closed the menu and left
  the keyboard with the list, so `e` opened the editor on the open TODO or
  the letters went into a half-typed subtask (F-053). A dialog a ⋯ row
  opened (Delete…, Keyboard shortcuts) closed to the list as well, so an
  empty subtask field's next subtask, `box`, opened Delete again with
  "Just this one" focused (F-054).

  In every cell the next letters land in the field ⋯ took the keyboard
  from, and no dialog opens. By mouse and keyboard, as Luke works; the
  checks are the store, and the blocker field's text on screen.

  Left out, with the reason: Mark done for the subtask and blocker fields
  (on "Pay the electricity bill" with a subtask it asks *Complete its
  subtasks?*, a dialog of its own; spex 375's and QA's runs cover the
  route without one) and the parent field (the same pane path as the
  blocker field, `@pane_fields`).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @pay "Pay the electricity bill"
  @water "Water the plants"

  @close_labels [
    again: "⋯ pressed again",
    esc: "Esc",
    list: "a press on the list area",
    band: "a press on the band's bare background",
    day: "Day",
    keep: "Delete… then Keep",
    delete_esc: "Delete… then Esc",
    help_esc: "Keyboard shortcuts then Esc",
    help_press: "Keyboard shortcuts then a press outside it"
  ]

  @mark_done_label "Mark done"

  # One spex per field and group, so each stays inside the gate's 180 s.
  # Mark done only for the search box (see the moduledoc).
  defp closes(ids, field) do
    labels = @close_labels ++ [mark_done: @mark_done_label]

    ids
    |> Enum.filter(&(&1 != :mark_done or field == :search))
    |> Enum.map(&{&1, Keyword.fetch!(labels, &1)})
  end

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    ViewportResizer.resize(1680, 1005)
    Process.sleep(900)
    on_exit(fn -> ViewStore.set_theme(:night) end)
    :ok
  end

  spex "⋯ gives the search box back: the menu's own closes",
    description: "shell spec §7 item 12, field search (T-182, T-183)",
    tags: [:menubar, :mouse, :subtask, :search, :keyboard, :dialog] do
    for {close, close_label} <- closes([:again, :esc, :list, :band, :day, :mark_done], :search) do
      scenario "the search box: the menu closes by #{close_label}" do
        given_ "the search box, with the keyboard", context do
          reset_at_night!()
          {:ok, Map.merge(context, ready!(:search))}
        end

        when_ "⋯ closes by #{close_label}, then the next letters", context do
          close_menu!(close)
          type_next!(:search)
          {:ok, context}
        end

        then_ "the letters landed in that field and no dialog opened", context do
          check!(:search, context)
          reset_at_night!()
          {:ok, context}
        end
      end
    end
  end

  spex "⋯ gives the search box back: a dialog a row opened",
    description: "shell spec §7 item 12, field search (T-182, T-183)",
    tags: [:menubar, :mouse, :subtask, :search, :keyboard, :dialog] do
    for {close, close_label} <- closes([:keep, :delete_esc, :help_esc, :help_press], :search) do
      scenario "the search box: the menu closes by #{close_label}" do
        given_ "the search box, with the keyboard", context do
          reset_at_night!()
          {:ok, Map.merge(context, ready!(:search))}
        end

        when_ "⋯ closes by #{close_label}, then the next letters", context do
          close_menu!(close)
          type_next!(:search)
          {:ok, context}
        end

        then_ "the letters landed in that field and no dialog opened", context do
          check!(:search, context)
          reset_at_night!()
          {:ok, context}
        end
      end
    end
  end

  spex "⋯ gives the empty subtask field back: the menu's own closes",
    description: "shell spec §7 item 12, field empty_subtask (T-182, T-183)",
    tags: [:menubar, :mouse, :subtask, :search, :keyboard, :dialog] do
    for {close, close_label} <-
          closes([:again, :esc, :list, :band, :day, :mark_done], :empty_subtask) do
      scenario "the empty subtask field: the menu closes by #{close_label}" do
        given_ "the empty subtask field, with the keyboard", context do
          reset_at_night!()
          {:ok, Map.merge(context, ready!(:empty_subtask))}
        end

        when_ "⋯ closes by #{close_label}, then the next letters", context do
          close_menu!(close)
          type_next!(:empty_subtask)
          {:ok, context}
        end

        then_ "the letters landed in that field and no dialog opened", context do
          check!(:empty_subtask, context)
          reset_at_night!()
          {:ok, context}
        end
      end
    end
  end

  spex "⋯ gives the empty subtask field back: a dialog a row opened",
    description: "shell spec §7 item 12, field empty_subtask (T-182, T-183)",
    tags: [:menubar, :mouse, :subtask, :search, :keyboard, :dialog] do
    for {close, close_label} <-
          closes([:keep, :delete_esc, :help_esc, :help_press], :empty_subtask) do
      scenario "the empty subtask field: the menu closes by #{close_label}" do
        given_ "the empty subtask field, with the keyboard", context do
          reset_at_night!()
          {:ok, Map.merge(context, ready!(:empty_subtask))}
        end

        when_ "⋯ closes by #{close_label}, then the next letters", context do
          close_menu!(close)
          type_next!(:empty_subtask)
          {:ok, context}
        end

        then_ "the letters landed in that field and no dialog opened", context do
          check!(:empty_subtask, context)
          reset_at_night!()
          {:ok, context}
        end
      end
    end
  end

  spex "⋯ gives the subtask field with text back: the menu's own closes",
    description: "shell spec §7 item 12, field subtask (T-182, T-183)",
    tags: [:menubar, :mouse, :subtask, :search, :keyboard, :dialog] do
    for {close, close_label} <- closes([:again, :esc, :list, :band, :day, :mark_done], :subtask) do
      scenario "the subtask field with text: the menu closes by #{close_label}" do
        given_ "the subtask field with text, with the keyboard", context do
          reset_at_night!()
          {:ok, Map.merge(context, ready!(:subtask))}
        end

        when_ "⋯ closes by #{close_label}, then the next letters", context do
          close_menu!(close)
          type_next!(:subtask)
          {:ok, context}
        end

        then_ "the letters landed in that field and no dialog opened", context do
          check!(:subtask, context)
          reset_at_night!()
          {:ok, context}
        end
      end
    end
  end

  spex "⋯ gives the subtask field with text back: a dialog a row opened",
    description: "shell spec §7 item 12, field subtask (T-182, T-183)",
    tags: [:menubar, :mouse, :subtask, :search, :keyboard, :dialog] do
    for {close, close_label} <- closes([:keep, :delete_esc, :help_esc, :help_press], :subtask) do
      scenario "the subtask field with text: the menu closes by #{close_label}" do
        given_ "the subtask field with text, with the keyboard", context do
          reset_at_night!()
          {:ok, Map.merge(context, ready!(:subtask))}
        end

        when_ "⋯ closes by #{close_label}, then the next letters", context do
          close_menu!(close)
          type_next!(:subtask)
          {:ok, context}
        end

        then_ "the letters landed in that field and no dialog opened", context do
          check!(:subtask, context)
          reset_at_night!()
          {:ok, context}
        end
      end
    end
  end

  spex "⋯ gives the blocker field back: the menu's own closes",
    description: "shell spec §7 item 12, field blocker (T-182, T-183)",
    tags: [:menubar, :mouse, :subtask, :search, :keyboard, :dialog] do
    for {close, close_label} <- closes([:again, :esc, :list, :band, :day, :mark_done], :blocker) do
      scenario "the blocker field: the menu closes by #{close_label}" do
        given_ "the blocker field, with the keyboard", context do
          reset_at_night!()
          {:ok, Map.merge(context, ready!(:blocker))}
        end

        when_ "⋯ closes by #{close_label}, then the next letters", context do
          close_menu!(close)
          type_next!(:blocker)
          {:ok, context}
        end

        then_ "the letters landed in that field and no dialog opened", context do
          check!(:blocker, context)
          reset_at_night!()
          {:ok, context}
        end
      end
    end
  end

  spex "⋯ gives the blocker field back: a dialog a row opened",
    description: "shell spec §7 item 12, field blocker (T-182, T-183)",
    tags: [:menubar, :mouse, :subtask, :search, :keyboard, :dialog] do
    for {close, close_label} <- closes([:keep, :delete_esc, :help_esc, :help_press], :blocker) do
      scenario "the blocker field: the menu closes by #{close_label}" do
        given_ "the blocker field, with the keyboard", context do
          reset_at_night!()
          {:ok, Map.merge(context, ready!(:blocker))}
        end

        when_ "⋯ closes by #{close_label}, then the next letters", context do
          close_menu!(close)
          type_next!(:blocker)
          {:ok, context}
        end

        then_ "the letters landed in that field and no dialog opened", context do
          check!(:blocker, context)
          reset_at_night!()
          {:ok, context}
        end
      end
    end
  end

  spex "⋯ gives the search box back after Delete… → Delete",
    description: "shell spec §4: the search box survives a delete (T-183)",
    tags: [:menubar, :mouse, :search, :keyboard, :dialog] do
    scenario "the search box gets the keyboard back after ⋯ → Delete… → Delete" do
      given_ "the search box with wat, a TODO open", context do
        reset_at_night!()
        {:ok, Map.merge(context, ready!(:search))}
      end

      when_ "⋯ → Delete… → Delete, then er", context do
        count = length(AppReset.todos().all)
        open_menu!()
        press!({:main_menu_row, :delete_todo})
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)), "Delete… opened nothing"
        Process.sleep(700)
        press!(:confirm_delete_yes)

        assert AppReset.wait_for_todos(&(length(&1.all) == count - 1), 5_000),
               "Delete deleted nothing"

        assert AppReset.wait_for_view(&(&1.dialog == nil))
        Process.sleep(400)
        Keyboard.type("er")
        {:ok, context}
      end

      then_ "the search is water", context do
        check!(:search, context)
        reset_at_night!()
        {:ok, context}
      end
    end
  end

  # -- the fields ------------------------------------------------------------

  defp ready!(:search) do
    AppReset.click_todo!(@water)
    assert AppReset.wait_for_view(&(&1.selected_uuid != nil)), "no TODO opened"
    Process.sleep(300)
    AppReset.focus_field!(:search_field)
    Process.sleep(200)
    Keyboard.type("wat")
    assert AppReset.wait_for_todos(&(&1.search == "wat")), "the search box took no typing"
    %{}
  end

  defp ready!(:empty_subtask) do
    open_subtask_field!()
    count = length(AppReset.todos().all)
    Keyboard.type("first")
    Process.sleep(200)
    Keyboard.chord(:key_enter)

    assert AppReset.wait_for_todos(&(length(&1.all) == count + 1), 5_000),
           "Enter filed no subtask"

    assert AppReset.wait_for_view(&(&1.focus == :subtask)),
           "the emptied field lost the keyboard before the menu"

    %{count: count + 1}
  end

  defp ready!(:subtask) do
    open_subtask_field!()
    count = length(AppReset.todos().all)
    Keyboard.type("abc")
    Process.sleep(300)
    assert AppReset.view().focus == :subtask, "the subtask field took no typing"
    %{count: count}
  end

  defp ready!(:blocker) do
    AppReset.click_todo!(@pay)
    assert AppReset.wait_for_on_screen?([:blocker_pick_field]), "the pane is not drawn"
    Process.sleep(300)
    AppReset.click_element_at!(:blocker_pick_field)

    assert AppReset.wait_for_view(&(&1.focus == :blocker_pick)),
           "the press left focus at #{inspect(AppReset.view().focus)}"

    Process.sleep(200)
    Keyboard.type("pa")
    Process.sleep(300)
    %{}
  end

  defp open_subtask_field! do
    AppReset.click_todo!(@pay)
    assert AppReset.wait_for_on_screen?([:subtask_field]), "the pane is not drawn"
    Process.sleep(300)
    AppReset.focus_field!(:subtask_field)
  end

  defp type_next!(:search), do: Keyboard.type("er")
  defp type_next!(:blocker), do: Keyboard.type("y")

  defp type_next!(field) when field in [:empty_subtask, :subtask] do
    Keyboard.type(if field == :subtask, do: "12", else: "box")
    Process.sleep(400)

    assert AppReset.view().dialog == nil,
           "the letters opened a dialog: " <>
             inspect(Map.take(AppReset.view(), [:dialog, :focus]))

    Keyboard.chord(:key_enter)
  end

  defp check!(:search, _context) do
    assert AppReset.wait_for_todos(&(&1.search == "water"), 3_000),
           "er did not reach the search box: search " <>
             inspect(AppReset.todos().search) <> ", view " <> inspect(view_bits())

    refute AppReset.view().editing?, "the e opened the editor"
    assert AppReset.view().dialog == nil, "a dialog opened: #{inspect(view_bits())}"
  end

  defp check!(:blocker, _context) do
    assert AppReset.wait_for_text?("pay"),
           "y did not reach the blocker field: #{inspect(view_bits())}"

    assert AppReset.view().focus == :blocker_pick,
           "the field lost the keyboard: #{inspect(view_bits())}"

    assert AppReset.view().dialog == nil, "a dialog opened: #{inspect(view_bits())}"
  end

  defp check!(field, context) when field in [:empty_subtask, :subtask] do
    title = if field == :subtask, do: "abc12", else: "box"

    assert AppReset.wait_for_todos(
             &(length(&1.all) == context.count + 1 and
                 Enum.any?(&1.all, fn todo -> todo.title == title end)),
             5_000
           ),
           "#{title} was not filed as a subtask: #{inspect(view_bits())}"
  end

  defp view_bits, do: Map.take(AppReset.view(), [:focus, :dialog, :editing?])

  # -- the closes ------------------------------------------------------------

  defp reset_at_night! do
    AppReset.reset!()
    AppReset.reset_view!()
    assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"
    # The reset rebuilds the layers; let it settle before the first press.
    Process.sleep(600)
  end

  defp press!(id) do
    {x, y} = AppReset.element_point!(id)
    Probes.click(x, y)
  end

  defp open_menu! do
    press!(:main_menu_button)
    assert AppReset.wait_for_text?("Keyboard shortcuts"), "the dots opened no menu"
    # Past the open's double-click hold (500 ms, QA B-156): a second press
    # inside it is the same click's and would not reach the dots.
    Process.sleep(700)
  end

  defp menu_shut! do
    assert AppReset.wait_for_no_text?("Keyboard shortcuts"), "the menu stayed open"
    Process.sleep(400)
  end

  defp close_menu!(:again) do
    open_menu!()
    press!(:main_menu_button)
    menu_shut!()
  end

  defp close_menu!(:esc) do
    open_menu!()
    Keyboard.chord(:key_esc)
    menu_shut!()
  end

  # Below the fixture's rows, left of the pane.
  defp close_menu!(:list) do
    open_menu!()
    Probes.click(700, 800)
    menu_shut!()
  end

  # Halfway between the view switch and + New TODO (U-154's bare point).
  defp close_menu!(:band) do
    open_menu!()
    {cx, _cy, cw, _ch} = AppReset.element_rect!(:view_seg_calendar)
    {nx, ny, _nw, nh} = AppReset.element_rect!(:new_todo)
    Probes.click(round((cx + cw + nx) / 2), round(ny + nh / 2))
    menu_shut!()
  end

  defp close_menu!(:day) do
    open_menu!()
    press!({:main_menu_theme, :day})
    assert AppReset.wait_for_view(&(&1.theme == :day)), "the press on Day did not switch"
    Process.sleep(900)
  end

  defp close_menu!(:mark_done) do
    open_menu!()
    press!({:main_menu_row, :toggle_complete})
    menu_shut!()
  end

  defp close_menu!(:keep) do
    open_delete!()
    press!(:confirm_delete_no)
    dialog_shut!()
  end

  defp close_menu!(:delete_esc) do
    open_delete!()
    Keyboard.chord(:key_esc)
    dialog_shut!()
  end

  defp close_menu!(:help_esc) do
    open_help!()
    Keyboard.chord(:key_esc)
    dialog_shut!()
  end

  defp close_menu!(:help_press) do
    open_help!()
    Probes.click(300, 900)
    dialog_shut!()
  end

  defp open_delete! do
    open_menu!()
    press!({:main_menu_row, :delete_todo})
    assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)), "Delete… opened nothing"
    # Past the dialog's opening-press guard (500 ms).
    Process.sleep(700)
  end

  defp open_help! do
    open_menu!()
    press!({:main_menu_row, :help})
    assert AppReset.wait_for_view(&(&1.dialog == :help)), "Keyboard shortcuts opened nothing"
    Process.sleep(700)
  end

  defp dialog_shut! do
    assert AppReset.wait_for_view(&(&1.dialog == nil)), "the dialog stayed open"
    Process.sleep(400)
  end
end
