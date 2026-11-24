defmodule TodoMe.MenuGivesKeyboardBackSpex do
  @moduledoc """
  The ⋯ menu gives the keyboard back to the field that had it, however it
  closes without sending it elsewhere, empty fields included (T-181, QA
  F-052, T-179 review nit 3; shell spec §4, §7 item 11).

  The press on ⋯ blurs the field typed in, and the keyboard went to the
  list: only Esc gave it back, and only to the search box. A press on ⋯
  again, or Day / Night, left it with the list, so the next letters ran as
  list commands (`e` opened the editor on the open TODO). An empty subtask
  field, left empty by Enter for the next subtask, lost it on every route,
  and `box` typed after a switch opened *Delete this TODO?* on the open
  TODO.

  By mouse and keyboard, as Luke works: presses on ⋯ and Day, real keys,
  and no press on the field afterwards. The checks are the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @title "Pay the electricity bill"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    ViewportResizer.resize(1680, 1005)
    Process.sleep(900)
    on_exit(fn -> ViewStore.set_theme(:night) end)
    :ok
  end

  spex "The ⋯ menu gives the keyboard back to the field that had it",
    description: "an empty subtask field and the search box keep typing after ⋯ (T-181)",
    tags: [:menubar, :mouse, :theme, :subtask, :search, :keyboard] do
    for {route, label} <- [
          {:again, "⋯ pressed again"},
          {:esc, "Esc"},
          {:day, "Day"}
        ] do
      scenario "an empty subtask field keeps the keyboard when the menu closes by #{label}" do
        given_ "a subtask filed by Enter, which leaves its field empty and typing", context do
          reset_at_night!()
          AppReset.click_todo!(@title)
          assert AppReset.wait_for_on_screen?([:subtask_field]), "the pane is not drawn"
          Process.sleep(300)
          AppReset.focus_field!(:subtask_field)
          count = length(AppReset.todos().all)
          Keyboard.type("first")
          Process.sleep(200)
          Keyboard.chord(:key_enter)

          assert AppReset.wait_for_todos(&(length(&1.all) == count + 1), 5_000),
                 "Enter filed no subtask"

          assert AppReset.wait_for_view(&(&1.focus == :subtask)),
                 "the emptied field lost the keyboard before the menu"

          {:ok, Map.put(context, :count, count + 1)}
        end

        when_ "the menu opens on ⋯ and closes by #{label}, then box and Enter", context do
          close_menu!(route)
          Keyboard.type("box")
          Process.sleep(400)

          assert AppReset.view().dialog == nil,
                 "box opened a dialog: #{inspect(Map.take(AppReset.view(), [:dialog, :focus]))}"

          Keyboard.chord(:key_enter)
          {:ok, context}
        end

        then_ "box is filed as a second subtask and nothing went missing", context do
          assert AppReset.wait_for_todos(
                   &(length(&1.all) == context.count + 1 and
                       Enum.any?(&1.all, fn todo -> todo.title == "box" end)),
                   5_000
                 ),
                 "box did not reach the subtask field: " <>
                   inspect(Map.take(AppReset.view(), [:focus, :dialog, :editing?]))

          reset_at_night!()
          {:ok, context}
        end
      end
    end

    for {route, label} <- [{:again, "⋯ pressed again"}, {:day, "Day"}] do
      scenario "the search box keeps the keyboard when the menu closes by #{label}" do
        given_ "wat typed into the search box after a press on it", context do
          reset_at_night!()
          AppReset.focus_field!(:search_field)
          Process.sleep(200)
          Keyboard.type("wat")
          assert AppReset.wait_for_todos(&(&1.search == "wat")), "the search box took no typing"
          {:ok, context}
        end

        when_ "the menu opens on ⋯ and closes by #{label}, then er", context do
          close_menu!(route)
          Keyboard.type("er")
          {:ok, context}
        end

        then_ "the search is water and nothing is being edited", context do
          assert AppReset.wait_for_todos(&(&1.search == "water"), 3_000),
                 "er did not reach the search box: search " <>
                   inspect(AppReset.todos().search) <>
                   ", view " <> inspect(Map.take(AppReset.view(), [:focus, :editing?]))

          refute AppReset.view().editing?, "the e opened the editor"
          reset_at_night!()
          {:ok, context}
        end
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

  defp open_menu! do
    {x, y} = AppReset.element_point!(:main_menu_button)
    Probes.click(x, y)
    assert AppReset.wait_for_text?("Keyboard shortcuts"), "the dots opened no menu"
    # Past the open's double-click hold (500 ms, QA B-156): a second press
    # inside it is the same click's and would not reach the dots.
    Process.sleep(700)
  end

  defp close_menu!(:again) do
    open_menu!()
    {x, y} = AppReset.element_point!(:main_menu_button)
    Probes.click(x, y)
    assert AppReset.wait_for_no_text?("Keyboard shortcuts"), "⋯ again left the menu open"
    Process.sleep(400)
  end

  defp close_menu!(:esc) do
    open_menu!()
    Keyboard.chord(:key_esc)
    assert AppReset.wait_for_no_text?("Keyboard shortcuts"), "Esc left the menu open"
    Process.sleep(400)
  end

  defp close_menu!(:day) do
    open_menu!()
    {x, y} = AppReset.element_point!({:main_menu_theme, :day})
    Probes.click(x, y)
    assert AppReset.wait_for_view(&(&1.theme == :day)), "the press on Day did not switch"
    Process.sleep(900)
  end
end
