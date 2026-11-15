defmodule TodoMe.SecondPressShutsToolbarListSpex do
  @moduledoc """
  A second press on an open toolbar list's own box shuts it, as a second
  press on a menubar icon shuts its menu.

  From QA B-417 (shift 20261018-170001): the list stayed open. While a list
  is open the bar captures the pointer, but a captured press over one of the
  bar's own primitives still arrives with that primitive's id, so the
  hit-tested "press on a closed box opens it" clause took it and opened the
  list again before the close branch was reached. Pressed by mouse, at the
  point the opening press used.

  The search's clear × had the same clause order (QA B-418): a press on it
  with a list open cleared the search and left the list open.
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

  spex "A second press on an open toolbar list's box shuts it",
    description: "Sort and Filter, each opened by a press on its box and pressed again there",
    tags: [:toolbar, :mouse] do
    scenario "the Sort list" do
      given_ "the Sort list opened by a press on its box", context do
        AppReset.reset_view!()
        point = open!(:sort_select, "Priority (low first)")
        {:ok, Map.put(context, :point, point)}
      end

      when_ "its box is pressed again", context do
        {x, y} = context.point
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the list is shut and stays shut", context do
        assert_shut!("Priority (low first)", "Sort")
        {:ok, context}
      end
    end

    scenario "the Filter list" do
      given_ "the Filter list opened by a press on its box", context do
        AppReset.reset_view!()
        point = open!(:filter_select, "Needs triage")
        {:ok, Map.put(context, :point, point)}
      end

      when_ "its box is pressed again", context do
        {x, y} = context.point
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the list is shut and stays shut", context do
        assert_shut!("Needs triage", "Filter")
        {:ok, context}
      end
    end

    scenario "the clear × pressed with the Sort list open" do
      given_ "wat typed into the search box, then the Sort list opened", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Process.sleep(200)
        Keyboard.type("wat")
        assert AppReset.wait_for_todos(&(&1.search == "wat")), "the search box took no typing"
        open!(:sort_select, "Priority (low first)")
        {:ok, context}
      end

      when_ "the clear × is pressed", context do
        AppReset.click_element_at!(:clear_search)
        {:ok, context}
      end

      then_ "the search is empty and the list is shut", context do
        assert AppReset.wait_for_todos(&(&1.search == ""), 1_500),
               "the × did not clear the search: #{inspect(AppReset.todos().search)}"

        assert_shut!("Priority (low first)", "Sort", "a press on the clear ×")
        {:ok, context}
      end
    end
  end

  defp open!(id, option) do
    point = AppReset.click_element_at!(id)
    assert AppReset.wait_for_text?(option), "the press on #{id} did not open its list"
    Process.sleep(300)
    point
  end

  defp assert_shut!(option, name, press \\ "the second press on its box") do
    assert AppReset.wait_for_no_text?(option, 1_500),
           "#{press} left the #{name} list open"

    Process.sleep(400)
    refute ScenicMcp.Query.text_visible?(option), "the #{name} list opened again"
  end
end
