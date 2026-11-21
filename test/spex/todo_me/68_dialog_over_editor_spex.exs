defmodule TodoMe.DialogOverEditorSpex do
  @moduledoc """
  A confirm opened over the details editor hands the keyboard back to it.

  From QA B-098 (shift 20261014-011001): with the editor open, the TODO
  menu's Delete TODO asked "Delete this TODO?". Keep left the draft in
  place, but the next keystroke landed at the start of the description
  (Keep sits over it, and the click focused it too); Esc left no field with
  the keyboard at all, so typing was silently lost.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "declining a delete returns to the editor",
    description: "the title keeps the keyboard; nothing lands in the description",
    tags: [:edit, :details, :delete, :focus] do
    scenario "Keep, by mouse" do
      when_ "a draft is typed, Delete TODO is chosen from the menu and Keep clicked", context do
        open_delete_over_draft!("Old idea")
        AppReset.click_element_at!(:confirm_delete_no)
        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end)
        Process.sleep(400)
        Keyboard.type("Y")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the keystroke went to the title, and the description is untouched", context do
        assert_saved!("Old idea DRAFTY", "no priority, needs triage")
        {:ok, context}
      end
    end

    scenario "Esc" do
      when_ "a draft is typed, Delete TODO is chosen from the menu and Esc pressed", context do
        open_delete_over_draft!("Old idea")
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end)
        Process.sleep(400)
        Keyboard.type("Q")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the keystroke went to the title", context do
        assert_saved!("Old idea DRAFTQ", "no priority, needs triage")
        {:ok, context}
      end
    end

    # QA B-106: Tab walked the editor's fields behind the confirm, so the
    # Tags field had the keyboard and its Esc cancelled the edit, draft and all.
    scenario "Tab, then Esc" do
      when_ "a draft is typed, Delete TODO is chosen, Tab and then Esc pressed", context do
        open_delete_over_draft!("Old idea")
        Keyboard.chord(:key_tab)
        Process.sleep(300)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> is_nil(view.dialog) end)
        Process.sleep(400)
        assert AppReset.view().editing?, "Esc on the confirm also cancelled the editor"
        Keyboard.type("T")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the draft survived and the keystroke went to the title", context do
        assert_saved!("Old idea DRAFTT", "no priority, needs triage")
        {:ok, context}
      end
    end
  end

  # QA B-099: the click that opens a menubar menu is a click outside the
  # title, which blurs it; Esc closed the menu and left no field focused.
  spex "dismissing a menubar menu returns to the editor",
    description: "a menu opened and closed again changes nothing about where typing goes",
    tags: [:edit, :details, :menubar, :focus] do
    scenario "TODO menu, then Esc" do
      when_ "a draft is typed, the TODO menu opened and Esc pressed", context do
        MemexSeeder.reset!()
        AppReset.reset_view!()
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        Process.sleep(500)
        Keyboard.chord(:key_e)
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        Keyboard.chord(:key_end)
        Keyboard.type(" DRAFT")
        Process.sleep(300)
        Probes.click_element("icon_menu_todo")
        assert AppReset.wait_for_text?("Complete / reopen"), "the TODO menu did not open"
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_no_text?("Complete / reopen"), "Esc did not close the menu"
        Process.sleep(400)
        Keyboard.type("Z")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the keystroke went to the title", context do
        assert_saved!("Old idea DRAFTZ", "no priority, needs triage")
        {:ok, context}
      end
    end
  end

  # QA B-100: the same blur from the press that opens a toolbar list. The
  # list closes through `ToolsBar.close_dropdown/1`, by Esc or by a choice.
  spex "dismissing a toolbar list returns to the editor",
    description: "Sort opened and closed again, or used, changes nothing about where typing goes",
    tags: [:edit, :details, :sort, :focus] do
    scenario "Sort list, then Esc" do
      when_ "a draft is typed, the Sort list opened and Esc pressed", context do
        type_draft!("Old idea")
        Probes.click_element("sort_select")
        assert AppReset.wait_for_text?("Title Z-A"), "the Sort list did not open"
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_no_text?("Title Z-A"), "Esc did not close the list"
        Process.sleep(400)
        Keyboard.type("Z")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the keystroke went to the title", context do
        assert_saved!("Old idea DRAFTZ", "no priority, needs triage")
        {:ok, context}
      end
    end

    scenario "Sort list, choosing a row" do
      when_ "a draft is typed and a sort chosen from the list", context do
        type_draft!("Old idea")
        before = AppReset.todos().sort
        AppReset.choose_option!(:sort_select, 1)

        assert AppReset.wait_for_todos(fn todos -> todos.sort != before end),
               "the click did not choose a sort"

        Process.sleep(400)
        Keyboard.type("Q")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the keystroke went to the title", context do
        assert_saved!("Old idea DRAFTQ", "no priority, needs triage")
        {:ok, context}
      end
    end
  end

  # QA B-152: the keyboard went back to the title whichever field had it,
  # so a keystroke meant for the description silently changed the title.
  spex "the keyboard goes back to the field that had it",
    description: "Typing in the description, a list or confirm closing returns there",
    tags: [:edit, :details, :sort, :focus] do
    scenario "Sort list from the description, then Esc" do
      when_ "the description is typed in, the Sort list opened and Esc pressed", context do
        type_description_draft!("Old idea")
        Probes.click_element("sort_select")
        assert AppReset.wait_for_text?("Title Z-A"), "the Sort list did not open"
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_no_text?("Title Z-A"), "Esc did not close the list"
        Process.sleep(400)
        Keyboard.type("Z")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the keystroke went to the description", context do
        assert_saved!("Old idea", "no priority, needs triage DRAFTZ")
        {:ok, context}
      end
    end

    # Not a row: a row's press also lands on the description under it and
    # moves its caret there, in the contrib TextField (B-152, upstream).
    scenario "TODO menu from the description, then Esc" do
      when_ "the description is typed in, the TODO menu opened and Esc pressed", context do
        type_description_draft!("Old idea")
        Probes.click_element("icon_menu_todo")
        assert AppReset.wait_for_text?("Delete TODO"), "the TODO menu did not open"
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_no_text?("Delete TODO"), "Esc did not close the menu"
        Process.sleep(400)
        Keyboard.type("Y")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the keystroke went to the description", context do
        assert_saved!("Old idea", "no priority, needs triage DRAFTY")
        {:ok, context}
      end
    end
  end

  # QA B-153: a view switch re-ran the pane's `init/3` (no `handle_update`),
  # so the draft went back to the stored TODO while the fields still showed
  # the typing, and Save saved nothing.
  spex "switching the view mid-edit keeps the draft for Save",
    description: "Kanban chosen while editing, then Ctrl+S, saves what was typed",
    tags: [:edit, :details, :view, :focus] do
    scenario "View → Kanban, then Ctrl+S" do
      when_ "a draft is typed, Kanban chosen and Ctrl+S pressed", context do
        type_draft!("Old idea")
        AppReset.press_element!(:view_seg_kanban)
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        assert AppReset.view().editing?, "the view switch closed the editor"
        Process.sleep(400)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the typed title was saved", context do
        assert_saved!("Old idea DRAFT", "no priority, needs triage")
        {:ok, context}
      end
    end
  end

  defp type_description_draft!(title) do
    MemexSeeder.reset!()
    AppReset.reset_view!()
    AppReset.click_todo!(title)
    assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
    Process.sleep(500)
    Keyboard.chord(:key_e)
    assert AppReset.wait_for_view(fn view -> view.editing? end)
    Process.sleep(500)
    Keyboard.chord(:key_tab)
    Process.sleep(200)
    Keyboard.chord(:key_end)
    Keyboard.type(" DRAFT")
    Process.sleep(300)
  end

  defp type_draft!(title) do
    MemexSeeder.reset!()
    AppReset.reset_view!()
    AppReset.click_todo!(title)
    assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
    Process.sleep(500)
    Keyboard.chord(:key_e)
    assert AppReset.wait_for_view(fn view -> view.editing? end)
    Process.sleep(500)
    Keyboard.chord(:key_end)
    Keyboard.type(" DRAFT")
    Process.sleep(300)
  end

  defp open_delete_over_draft!(title) do
    MemexSeeder.reset!()
    AppReset.reset_view!()
    AppReset.click_todo!(title)
    assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
    Process.sleep(500)
    Keyboard.chord(:key_e)
    assert AppReset.wait_for_view(fn view -> view.editing? end)
    Process.sleep(500)
    Keyboard.chord(:key_end)
    Keyboard.type(" DRAFT")
    Process.sleep(300)
    Probes.click_element("icon_menu_todo")
    Process.sleep(400)
    click_row!("icon_menu_todo_menu_delete_todo")
    assert AppReset.wait_for_view(fn view -> view.dialog == :confirm_delete end)
    assert AppReset.view().editing?, "the delete confirm closed the editor"
    Process.sleep(400)
  end

  defp assert_saved!(title, description) do
    assert AppReset.wait_for_todos(fn todos ->
             Enum.any?(todos.all, &(&1.title == title and &1.data == description))
           end),
           "expected #{inspect(title)} / #{inspect(description)}, storage holds " <>
             inspect(
               AppReset.todos().all
               |> Enum.filter(&String.starts_with?(&1.title, "Old idea"))
               |> Enum.map(&{&1.title, &1.data})
             )
  end

  # Menu rows register under string ids with screen bounds; click the centre.
  defp click_row!(row_id, tries \\ 10) do
    case row_bounds(row_id) do
      %{left: x, top: y, width: w, height: h} ->
        Probes.click(x + w / 2, y + h / 2)
        Process.sleep(500)

      nil when tries > 0 ->
        Process.sleep(150)
        click_row!(row_id, tries - 1)

      nil ->
        raise "menu row #{inspect(row_id)} is not registered — is its menu open?"
    end
  end

  defp row_bounds(row_id) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    Enum.find_value(elements, fn element ->
      id = Map.get(element, "raw_id") || Map.get(element, :raw_id)

      if to_string(id) == row_id do
        bounds = Map.get(element, "bounds") || Map.get(element, :bounds)

        %{
          left: Map.get(bounds, "left") || Map.get(bounds, :left),
          top: Map.get(bounds, "top") || Map.get(bounds, :top),
          width: Map.get(bounds, "width") || Map.get(bounds, :width),
          height: Map.get(bounds, "height") || Map.get(bounds, :height)
        }
      end
    end)
  end
end
