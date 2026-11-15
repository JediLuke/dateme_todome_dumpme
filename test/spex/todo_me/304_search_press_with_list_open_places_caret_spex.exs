defmodule TodoMe.SearchPressWithListOpenPlacesCaretSpex do
  @moduledoc """
  A press in the search box while a toolbar list is open puts the caret
  under the press, as the same press does with every list shut.

  From QA B-421 (shift 20261018-191001), B-419's leftover: while a list is
  open the bar captures the pointer, so the search's TextField never heard
  the press. B-419 handed the box the keyboard, but the caret stayed where
  the field had kept it (the end of "water"), so a letter meant for the
  front of the query went on the end. Pressed by mouse in the box's left
  padding, ahead of the first letter (column 0 whatever the font), and
  typed with real key presses.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A press in the search box with a toolbar list open places the caret",
    description: "water searched, Sort or Filter open, the box pressed at its start, z typed",
    tags: [:toolbar, :search, :mouse] do
    scenario "the Sort list open" do
      given_ "water searched and the Sort list open", context do
        search_then_open!(:sort_select, "Priority (low first)")
        {:ok, context}
      end

      when_ "the box is pressed ahead of its first letter and z typed", context do
        press_box_start_and_type!()
        {:ok, context}
      end

      then_ "the list is shut and the z went in front", context do
        assert_typed_at_start!("Priority (low first)", "Sort")
        {:ok, context}
      end
    end

    scenario "the Filter list open" do
      given_ "water searched and the Filter list open", context do
        search_then_open!(:filter_select, "Needs triage")
        {:ok, context}
      end

      when_ "the box is pressed ahead of its first letter and z typed", context do
        press_box_start_and_type!()
        {:ok, context}
      end

      then_ "the list is shut and the z went in front", context do
        assert_typed_at_start!("Needs triage", "Filter")
        {:ok, context}
      end
    end
  end

  defp search_then_open!(id, option) do
    AppReset.reset_view!()

    assert AppReset.wait_for_todos(&(&1.search == "")),
           "the search did not start empty: #{inspect(AppReset.todos().search)}"

    {x, y} = search_origin!()
    AppReset.focus_point!({x + 60, y + 10})
    Keyboard.type("water")

    assert AppReset.wait_for_todos(&(&1.search == "water"), 2_000),
           "typing water into the search box gave #{inspect(AppReset.todos().search)}"

    AppReset.click_element_at!(id)
    assert AppReset.wait_for_text?(option), "the press on #{id} did not open its list"
    Process.sleep(300)
  end

  # The field's text starts 10 px in: a press 3 px in is ahead of the first
  # letter, so the caret it places is column 0.
  defp press_box_start_and_type! do
    {x, y} = search_origin!()
    Probes.click(x + 3, y + 10)
    Process.sleep(400)
    Keyboard.type("z")
  end

  defp search_origin! do
    case ScenicMcp.Tools.hover_element(%{"element_id" => "search_field"}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find the search box: #{inspect(other)}"
    end
  end

  defp assert_typed_at_start!(option, name) do
    assert AppReset.wait_for_no_text?(option, 1_500),
           "a press in the search box left the #{name} list open"

    assert AppReset.wait_for_todos(&(&1.search != "water"), 2_000),
           "the search took no z after the press (view " <>
             "#{inspect(Map.take(AppReset.view(), [:focus, :dialog, :editing?]))})"

    Process.sleep(200)
    search = AppReset.todos().search

    assert search == "zwater",
           "a press ahead of the first letter with the #{name} list open left the caret " <>
             "where the field kept it: search #{inspect(search)}, not \"zwater\""

    view = AppReset.view()
    assert view.focus == :search, "the keyboard is not in the search box: #{inspect(view.focus)}"
    assert view.dialog == nil, "a typed letter opened #{inspect(view.dialog)}"
  end
end
