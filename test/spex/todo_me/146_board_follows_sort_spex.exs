defmodule TodoMe.BoardFollowsSortSpex do
  @moduledoc """
  On the board, each column follows the Sort box. Under "Default" the board
  keeps its own order: priority, then newest.

  From QA Q-038 (B-176): with the Sort box reading "Due date (soonest)",
  View → Kanban still put "Pay the electricity bill" (due in 5 days) above
  "Fix the leaking tap" (overdue): every column was re-sorted by priority,
  so no Sort choice changed the board while the box named one. The user's
  answer: "Option 1. On the board, each column follows the Sort box."
  The sort is picked with the mouse from the Sort box, on the board.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.AppReset

  # Indices in the toolbar's Sort box (`tools_bar.ex`).
  @default 0
  @title_desc 7

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    # As spex 02: a publish during the tools bar's boot kills its dropdowns.
    Process.sleep(3_000)
    AppReset.reset!()
    :ok
  end

  defp untriaged(todos) do
    {_key, _title, items} = Enum.find(todos.board, fn {key, _t, _i} -> key == :untriaged end)
    items
  end

  # Unset priority (0 here) files after every set one.
  defp rank(todo) do
    case AppReset.priority_of(todo) do
      0 -> 1_000
      priority -> priority
    end
  end

  # The untriaged titles in the order they are drawn, top to bottom.
  defp drawn_untriaged(titles) do
    ScenicMcp.Query.text_with_positions()
    |> Enum.map(& &1.text)
    |> Enum.filter(&(&1 in titles))
    |> Enum.uniq()
  end

  defp pick_sort!(index, sort) do
    # The last pick holds the pointer for 500 ms (B-154).
    Process.sleep(600)
    AppReset.choose_option!(:sort_select, index)

    assert AppReset.wait_for_todos(fn todos -> todos.sort == sort end),
           "the Sort box did not pick #{inspect(sort)}"
  end

  spex "The board follows the Sort box",
    description: "each column follows the sort; Default keeps priority, then newest",
    tags: [:kanban, :sort, :mouse] do
    scenario "Title Z-A orders every column; Default goes back to priority" do
      given_ "the board, with Default picked from the Sort box", context do
        AppReset.reset_view!()
        Probes.send_keys("tab", [])
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        assert AppReset.wait_for_text_matching?(~r/^Untriaged  \d+$/)
        pick_sort!(@default, :default)
        {:ok, context}
      end

      then_ "under Default the untriaged column runs by priority, unset last", context do
        ranks =
          AppReset.todos()
          |> untriaged()
          |> Enum.map(&rank/1)

        assert length(ranks) >= 3
        assert ranks == Enum.sort(ranks), "Default is not by priority: #{inspect(ranks)}"
        {:ok, context}
      end

      when_ "Title Z-A is picked from the Sort box", context do
        pick_sort!(@title_desc, :title_desc)
        {:ok, context}
      end

      then_ "every column, and the untriaged one on screen, runs Z to A", context do
        todos = AppReset.todos()

        for {key, _title, items} <- todos.board do
          titles = Enum.map(items, & &1.title)
          expected = Enum.sort_by(titles, &String.downcase/1, :desc)
          assert titles == expected, "#{key} is not Z-A: #{inspect(titles)}"
        end

        # A title too wide for its card is ellipsised, so only the ones
        # drawn in full are compared, in the store's order.
        titles = Enum.map(untriaged(todos), & &1.title)
        Process.sleep(400)
        drawn = drawn_untriaged(titles)
        assert length(drawn) >= 3, "too few untriaged titles drawn in full: #{inspect(drawn)}"

        assert drawn == Enum.filter(titles, &(&1 in drawn)),
               "the board draws #{inspect(drawn)}, not in the order #{inspect(titles)}"

        {:ok, context}
      end

      when_ "Default is picked again", context do
        pick_sort!(@default, :default)
        {:ok, context}
      end

      then_ "the board is back on priority", context do
        ranks =
          AppReset.todos()
          |> untriaged()
          |> Enum.map(&rank/1)

        assert ranks == Enum.sort(ranks), "Default is not by priority: #{inspect(ranks)}"
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
