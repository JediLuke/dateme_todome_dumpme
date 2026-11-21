defmodule TodoMe.DoubleClickSearchSuggestionSpex do
  @moduledoc """
  A double-click on a search-bar suggestion picks that suggestion once: the
  second press is the double-click's tail, not a press on the row the
  popup redrew under the pointer.

  From QA B-334 (shift 20261017-080001, P2-03 pass 2, mouse only): picking
  `status:` redraws the popup with the status values in the same rows, so a
  double-click's second press picked the first value, unseen, and the list
  filtered to it. "+ add a filter" the same: its press lists the facets
  where it was drawn, and the second press picked `tag:`. Real presses 60 ms
  apart; asserted against the store's search.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    on_exit(fn -> AppReset.reset_view!() end)
    :ok
  end

  # The popup sits 2 px under the band's bar (10..42) in rows 26 px tall, as
  # spex 28 places it: the centre of row `index`.
  defp row(index), do: {60, 44 + 15 + index * 26}

  defp double_click({x, y}) do
    Probes.click(x, y)
    Process.sleep(60)
    Probes.click(x, y)
    Process.sleep(900)
  end

  defp assert_nothing_opened! do
    selected = AppReset.view().selected_uuid
    assert selected == nil, "the second press opened a TODO under the popup: #{inspect(selected)}"
  end

  defp type_in_search!(text) do
    AppReset.reset_view!()
    assert AppReset.wait_for_todos(&(&1.search == ""))
    AppReset.focus_field!(:search_field)
    Process.sleep(200)
    Keyboard.type(text)

    assert AppReset.wait_for_todos(&(&1.search == text)),
           "#{inspect(text)} never reached the search"
  end

  spex "A double-clicked search suggestion picks only itself",
    description: "the row holds the pointer; the row redrawn under it gets no press",
    tags: [:query, :double_click, :mouse] do
    scenario "`status:`, double-clicked after typing `sta`" do
      given_ "the search bar offering `status:`", context do
        type_in_search!("sta")
        assert AppReset.wait_for_text_matching?(~r/^status:$/), "the popup offered no status:"
        Process.sleep(300)
        {:ok, Map.put(context, :point, row(0))}
      end

      when_ "`status:` is double-clicked", context do
        double_click(context.point)
        {:ok, context}
      end

      then_ "the search reads `status:`, waiting for a value", context do
        assert AppReset.wait_for_todos(&(&1.search != "sta")), "the pick never reached the search"
        search = AppReset.todos().search

        assert search == "status:",
               "the second press picked a value nobody saw: #{inspect(search)}"

        assert_nothing_opened!()
        {:ok, context}
      end
    end

    scenario "\"+ add a filter\", double-clicked after a picked value" do
      given_ "`status:blocked ` picked by mouse, the popup offering \"+ add a filter\"",
             context do
        type_in_search!("sta")
        assert AppReset.wait_for_text_matching?(~r/^status:$/), "the popup offered no status:"
        Process.sleep(300)
        {x, y} = row(0)
        Probes.click(x, y)
        assert AppReset.wait_for_todos(&(&1.search == "status:")), "status: was not picked"
        assert AppReset.wait_for_text_matching?(~r/^status:blocked/), "no status:blocked row"
        Process.sleep(700)
        # untriaged, in_progress, blocked
        {x, y} = row(2)
        Probes.click(x, y)

        assert AppReset.wait_for_todos(&(&1.search == "status:blocked ")),
               "blocked was not picked"

        assert AppReset.wait_for_text_matching?(~r/add a filter/), "no \"+ add a filter\" row"
        Process.sleep(700)
        {:ok, Map.put(context, :point, row(0))}
      end

      when_ "\"+ add a filter\" is double-clicked", context do
        double_click(context.point)
        {:ok, context}
      end

      then_ "the facets are offered and the search is unchanged", context do
        search = AppReset.todos().search

        assert search == "status:blocked ",
               "the second press picked a facet nobody saw: #{inspect(search)}"

        assert AppReset.wait_for_text_matching?(~r/^tag:$/), "the facets were not offered"
        assert_nothing_opened!()
        {:ok, context}
      end
    end
  end
end
