defmodule TodoMe.DueSoonestSortSpex do
  @moduledoc """
  The Sort list offers "Due date (soonest first)": by the action date (due,
  else planned), overdue first, undated last, ties by title.

  From QA Q-030 (shift 20261014-071001, answered 2026-10-14): the Sort list
  had no way to put the TODO due Dec 31 above the one due Jan 1.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  # Default, Priority (high first), Priority (low first), then this one.
  @due_soonest_index 3

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "Due date sort", description: "soonest action date first", tags: [:sort] do
    scenario "picking Due date (soonest first) by mouse" do
      given_ "the fixture, with two TODOs given only a planned date", context do
        AppReset.reset!()
        AppReset.reset_view!()

        today = TodoStore.sync().today
        # The fixture's dues: "Fix the leaking tap" three days ago, "Pay the
        # electricity bill" in five. A planned day between them, and one on
        # the bill's own day, which ties and so goes by title.
        TodoStore.set_planned_date(uuid_of("Write TodoMe spex"), Date.add(today, 2))
        TodoStore.set_planned_date(uuid_of("Old idea"), Date.add(today, 5))

        assert AppReset.wait_for_todos(fn snap ->
                 Enum.count(snap.all, &planned?/1) == 2
               end),
               "the planned dates never reached the store"

        {:ok, context}
      end

      when_ "the Sort list's Due date (soonest first) is pressed", context do
        AppReset.choose_option!(:sort_select, @due_soonest_index)

        assert AppReset.wait_for_todos(fn snap -> snap.sort == :due_soonest end),
               "the Sort list's fourth row did not choose Due date (soonest first)"

        {:ok, context}
      end

      then_ "the store holds the overdue one first and the undated ones last, by title",
            context do
        # Done and cancelled come after every open TODO (QA Q-042); the
        # fixture's two are undated, so they close the list, by title.
        undated =
          AppReset.todos().visible
          |> Enum.reject(&(dated?(&1) or &1.status in ["done", "cancelled"]))
          |> Enum.map(& &1.title)
          |> Enum.sort_by(&String.downcase/1)

        expected =
          [
            "Fix the leaking tap",
            "Write TodoMe spex",
            "Old idea",
            "Pay the electricity bill"
          ] ++ undated ++ ["Cancelled thing", "Shipped it"]

        assert titles() == expected,
               "the Due date sort gave #{inspect(titles())}, expected #{inspect(expected)}"

        {:ok, context}
      end

      then_ "the list draws that order, and the box names the sort", context do
        drawn = AppReset.rendered_titles()
        assert drawn == Enum.take(titles(), length(drawn))
        assert hd(drawn) == "Fix the leaking tap"

        # The closed box shortens a long label rather than drawing it under
        # its caret (B-101), so look for the start of it. Not a bare "Due
        # date": the dialog's and the pane's date pickers draw that as their
        # placeholder whatever the sort (QA B-366).
        assert AppReset.wait_for_text_matching?(~r/^Due date \(/),
               "the Sort box does not name the due sort"

        {:ok, context}
      end
    end
  end

  defp titles, do: Enum.map(AppReset.todos().visible, & &1.title)

  defp uuid_of(title) do
    %{uuid: uuid} = Enum.find(AppReset.todos().all, &(&1.title == title))
    uuid
  end

  defp planned?(todo), do: meta(todo, "planned_date") != nil
  defp dated?(todo), do: planned?(todo) or meta(todo, "due_date") != nil

  defp meta(%{meta: [first | _]}, key) when is_map(first), do: Map.get(first, key)
  defp meta(_todo, _key), do: nil
end
