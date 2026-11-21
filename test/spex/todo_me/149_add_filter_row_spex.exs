defmodule TodoMe.AddFilterRowSpex do
  @moduledoc """
  After a value is picked from the search popup, the results show under one
  muted `+ add a filter` row, and pressing that row opens the facets.

  From QA Q-032 (answered 2026-10-14, option 1): picking `status:blocked`
  reopened all eight facets over the list at once, hiding its one result
  until Enter or Esc. The mouse-only route to a whole query stays, at the
  cost of one press on the row.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  # The popup sits 2 px under the bar (10..42 since T-95 part 2); its rows are 26 px.
  @first_row_y 44 + 15
  # Inside the facet list's second row (72..96) and the list's first row.
  @under_first_result_y 94

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "A picked value shows its results under + add a filter",
    description: "the facets wait for a press instead of covering the results",
    tags: [:query, :search] do
    scenario "by mouse: pick a value, open its result, then add a filter" do
      given_ "status: typed into the bar and blocked picked from the popup", context do
        AppReset.reset!()
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type("status:")
        assert AppReset.wait_for_todos(&(&1.search == "status:"))
        Process.sleep(400)
        # untriaged, in_progress, blocked: the third value row.
        Probes.click(60, @first_row_y + 2 * 26)

        assert AppReset.wait_for_todos(&(&1.search == "status:blocked ")),
               "clicking status:blocked did not complete the token " <>
                 "(search = #{inspect(AppReset.todos().search)})"

        [blocked] = AppReset.todos().visible
        Process.sleep(500)
        {:ok, Map.put(context, :blocked, blocked)}
      end

      then_ "one + add a filter row shows, and the result under it takes a press", context do
        assert AppReset.wait_for_text_matching?(~r/^\+ add a filter$/),
               "no + add a filter row after the pick"

        # The eight facets used to sit here, so this press took `status:`.
        Probes.click(60, @under_first_result_y)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.blocked.uuid)),
               "a press on the picked value's result did not open it " <>
                 "(selected = #{inspect(AppReset.view().selected_uuid)}, search = " <>
                 "#{inspect(AppReset.todos().search)})"

        assert AppReset.todos().search == "status:blocked "
        {:ok, context}
      end

      then_ "pressing + add a filter opens the facets, and a facet completes", context do
        AppReset.focus_field!(:search_field)
        Process.sleep(400)
        Probes.click(60, @first_row_y)
        Process.sleep(500)

        assert AppReset.todos().search == "status:blocked ",
               "pressing + add a filter changed the search " <>
                 "(search = #{inspect(AppReset.todos().search)})"

        Probes.click(60, @first_row_y)

        assert AppReset.wait_for_todos(&(&1.search == "status:blocked tag:")),
               "the facets did not open from + add a filter " <>
                 "(search = #{inspect(AppReset.todos().search)})"

        {:ok, context}
      end
    end

    scenario "by keys: Tab on + add a filter opens the facets" do
      given_ "status:blocked picked with Down and Enter", context do
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type("status:")
        assert AppReset.wait_for_todos(&(&1.search == "status:"))
        Process.sleep(300)
        Enum.each(1..3, fn _ -> Keyboard.chord(:key_down) end)
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(&(&1.search == "status:blocked ")),
               "Down Down Down Enter did not pick status:blocked " <>
                 "(search = #{inspect(AppReset.todos().search)})"

        Process.sleep(300)
        {:ok, context}
      end

      then_ "the first Tab opens the facets, the second completes tag:", context do
        Keyboard.chord(:key_tab)
        Process.sleep(400)
        assert AppReset.todos().search == "status:blocked "
        Keyboard.chord(:key_tab)

        assert AppReset.wait_for_todos(&(&1.search == "status:blocked tag:")),
               "Tab, Tab after a pick did not complete tag: " <>
                 "(search = #{inspect(AppReset.todos().search)})"

        {:ok, context}
      end
    end
  end
end
