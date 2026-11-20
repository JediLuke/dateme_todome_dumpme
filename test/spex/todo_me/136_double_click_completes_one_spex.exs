defmodule TodoMe.DoubleClickCompletesOneSpex do
  @moduledoc """
  A double-click on a checkbox completes the one TODO under it, even when
  that TODO leaves the spot and another slides into its place.

  From QA B-232 (shift 20261015-174001): under a search for open TODOs, the
  first press completed the row, the row left the list, the next row slid up
  under the pointer and the second press completed that one too; a board
  card's checkbox did the same as its card moved to Done. B-223 had held off
  a second press only on the *same* TODO. Real presses 60 ms apart, at one
  point; asserted against the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.AppReset

  @check_x 16

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp done_titles,
    do: for(t <- AppReset.todos().all, t.status == "done", do: t.title) |> Enum.sort()

  # Two real presses at the same point, 60 ms apart: a person's double-click.
  defp double_click!(x, y) do
    Probes.click(x, y)
    Process.sleep(60)
    Probes.click(x, y)
  end

  # The topmost Untriaged card's left edge and top, from where the board drew
  # it (pane-local; the board starts under the title and tools bars).
  defp topmost_untriaged_card! do
    {_key, _title, items} =
      Enum.find(AppReset.todos().board, fn {k, _t, _i} -> k == :untriaged end)

    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    items
    |> Enum.map(fn todo -> {todo, card_bounds!(elements, todo.uuid)} end)
    |> Enum.min_by(fn {_todo, {_left, top}} -> top end)
  end

  defp card_bounds!(elements, uuid) do
    element =
      Enum.find(elements, fn e ->
        id = Map.get(e, "raw_id") || Map.get(e, :raw_id)
        id == {:todo_card, uuid} or id == inspect({:todo_card, uuid})
      end) || raise "no card with uuid #{uuid} in the semantic table"

    bounds = Map.get(element, "bounds") || Map.get(element, :bounds)

    {Map.get(bounds, "left") || Map.get(bounds, :left),
     Map.get(bounds, "top") || Map.get(bounds, :top)}
  end

  spex "A double-clicked checkbox completes only the TODO it was pressed on",
    description: "the second press does not complete the TODO that slid into its place",
    tags: [:complete, :mouse] do
    scenario "the list under a search for open TODOs" do
      given_ "the list showing only open TODOs", context do
        AppReset.reset!()
        AppReset.reset_view!()
        TodoStore.set_search("is:open")
        assert AppReset.wait_for_todos(&(&1.search == "is:open"))
        Process.sleep(400)
        [first, second | _] = AppReset.todos().visible

        {:ok,
         Map.merge(context, %{first: first.title, second: second.title, before: done_titles()})}
      end

      when_ "the first row's checkbox is double-clicked", context do
        {x, y} = AppReset.row_point!(context.first, @check_x)
        double_click!(x, y)
        {:ok, context}
      end

      then_ "only the first row's TODO is done", context do
        Process.sleep(800)
        assert AppReset.todo!(context.first).status == "done"

        assert done_titles() == Enum.sort([context.first | context.before]),
               "#{inspect(context.second)} was completed too: #{inspect(done_titles())}"

        {:ok, context}
      end
    end

    scenario "a board card's checkbox" do
      given_ "the board", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        Process.sleep(600)
        {todo, {left, top}} = topmost_untriaged_card!()
        {:ok, Map.merge(context, %{todo: todo.title, at: {left, top}, before: done_titles()})}
      end

      when_ "the topmost Untriaged card's checkbox is double-clicked", context do
        {left, top} = context.at
        double_click!(left + @check_x, 56 + 52 + top + 32)
        {:ok, context}
      end

      then_ "only that card's TODO is done", context do
        Process.sleep(800)
        assert AppReset.todo!(context.todo).status == "done"

        assert done_titles() == Enum.sort([context.todo | context.before]),
               "another card was completed too: #{inspect(done_titles())}"

        ViewStore.show_list()
        {:ok, context}
      end
    end
  end
end
