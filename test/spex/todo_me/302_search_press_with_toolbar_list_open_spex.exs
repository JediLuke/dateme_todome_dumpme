defmodule TodoMe.SearchPressWithToolbarListOpenSpex do
  @moduledoc """
  A press in the search box while a toolbar list is open shuts the list and
  puts the keyboard in the search box, as the same press does with every
  list shut.

  From QA B-419 (shift 20261018-180001): while a list is open the bar
  captures the pointer, and Scenic gives a captured press to the capturer
  only, so the search's TextField never heard it. The list shut, but the
  search stayed blurred and the letters typed next went to the list as
  shortcuts. Pressed by mouse inside the box, typed with real key presses,
  with the list opened while the keyboard was on the list (a list opened
  from the search box already hands it back: QA B-415).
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

  spex "A press in the search box with a toolbar list open takes the typing",
    description: "Sort or Filter open, the search box pressed, wat typed",
    tags: [:toolbar, :search, :mouse] do
    scenario "the Sort list open" do
      given_ "the keyboard on the list and the Sort list open", context do
        open_from_list!(:sort_select, "Priority (low first)")
        {:ok, context}
      end

      when_ "the search box is pressed and wat typed", context do
        press_search_and_type!()
        {:ok, context}
      end

      then_ "the list is shut and the search holds wat", context do
        assert_typed_into_search!("Priority (low first)", "Sort")
        {:ok, context}
      end
    end

    scenario "the Filter list open" do
      given_ "the keyboard on the list and the Filter list open", context do
        open_from_list!(:filter_select, "Needs triage")
        {:ok, context}
      end

      when_ "the search box is pressed and wat typed", context do
        press_search_and_type!()
        {:ok, context}
      end

      then_ "the list is shut and the search holds wat", context do
        assert_typed_into_search!("Needs triage", "Filter")
        {:ok, context}
      end
    end
  end

  defp open_from_list!(id, option) do
    AppReset.reset_view!()

    assert AppReset.wait_for_view(&(&1.focus == :list and &1.dialog == nil)),
           "the keyboard is not on the list: #{inspect(AppReset.view())}"

    AppReset.click_element_at!(id)
    assert AppReset.wait_for_text?(option), "the press on #{id} did not open its list"
    Process.sleep(300)
  end

  # Inside the box, clear of its edges: the field registers its origin.
  defp press_search_and_type! do
    {x, y} = search_origin!()
    Probes.click(x + 60, y + 10)
    Process.sleep(400)
    Keyboard.type("wat")
  end

  defp search_origin! do
    case ScenicMcp.Tools.hover_element(%{"element_id" => "search_field"}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find the search box: #{inspect(other)}"
    end
  end

  defp assert_typed_into_search!(option, name) do
    assert AppReset.wait_for_no_text?(option, 1_500),
           "a press in the search box left the #{name} list open"

    assert AppReset.wait_for_todos(&(&1.search == "wat"), 2_000),
           "the search took none of wat after the press (search " <>
             "#{inspect(AppReset.todos().search)}, view #{inspect(Map.take(AppReset.view(), [:focus, :dialog, :editing?]))})"

    view = AppReset.view()
    assert view.focus == :search, "the keyboard is not in the search box: #{inspect(view.focus)}"
    assert view.dialog == nil, "a typed letter opened #{inspect(view.dialog)}"
  end
end
