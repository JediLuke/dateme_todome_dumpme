defmodule TodoMe.GUI.Components.MainMenuTest do
  @moduledoc """
  The one menu's content as data (T-97 part 1a): its heading names the TODO
  its rows act on, and a row is live exactly when its key would act.
  """
  use ExUnit.Case, async: true

  alias TodoMe.GUI.Components.MainMenu
  alias TodoMe.TestSupport.TidBitFactory

  defp todo(attrs), do: TidBitFactory.build(attrs)

  defp snapshots(all, cursor, view) do
    todos = %{all: all, visible: all, rows: all, cursor: cursor, search: "", board: []}
    {todos, Map.merge(%{mode: :list, focus: :list, selected_uuid: nil}, view)}
  end

  defp labels(model), do: Enum.map(model.rows, &if(&1 == :divider, do: :divider, else: &1.label))
  defp live(model), do: for(%{enabled?: true} = row <- model.rows, do: row.id)

  test "in the list the heading is the cursor's TODO and every row is live" do
    water = todo(%{uuid: "w", title: "Water the plants"})
    {todos, view} = snapshots([water], "w", %{})
    model = MainMenu.model(todos, view)

    assert model.heading == "WATER THE PLANTS"

    assert labels(model) == [
             "Open",
             "Edit",
             "Mark done",
             "Delete…",
             :divider,
             "Keyboard shortcuts"
           ]

    assert Enum.map(Enum.reject(model.rows, &(&1 == :divider)), & &1.key) ==
             ["enter", "e", "space", "x", "?"]

    assert live(model) == [:open_details, :edit_todo, :toggle_complete, :delete_todo, :help]
  end

  test "with no cursor the heading says so and only Keyboard shortcuts is live" do
    {todos, view} = snapshots([], nil, %{})
    model = MainMenu.model(todos, view)

    assert model.heading == "NO TODO HIGHLIGHTED"
    assert live(model) == [:help]
  end

  test "a done TODO's row reads Reopen" do
    shipped = todo(%{uuid: "s", title: "Shipped it", status: "done"})
    {todos, view} = snapshots([shipped], "s", %{})

    assert "Reopen" in labels(MainMenu.model(todos, view))
  end

  test "in the calendar the heading is the TODO open in the pane, not the cursor" do
    water = todo(%{uuid: "w", title: "Water the plants"})
    cobalt = todo(%{uuid: "c", title: "Plan the cobalt expedition"})

    {todos, view} = snapshots([water, cobalt], "w", %{mode: :calendar, selected_uuid: "c"})
    model = MainMenu.model(todos, view)
    assert model.heading == "PLAN THE COBALT EXPEDITION"
    assert :open_details in live(model)

    {todos, view} = snapshots([water, cobalt], "w", %{mode: :calendar})
    model = MainMenu.model(todos, view)
    assert model.heading == "NO TODO OPEN"
    assert live(model) == [:help]
  end

  describe "drawing" do
    alias TodoMe.GUI.Theme

    # Scenic stores a fill normalised: `:clear` is a transparent RGBA.
    defp fill(graph, id) do
      [primitive] = Scenic.Graph.get(graph, id)
      {:color, {:color_rgba, rgba}} = primitive.styles.fill
      rgba
    end

    defp rgba({r, g, b}), do: {r, g, b, 255}

    test "every row is a pressable shape, and a disabled row never lights" do
      {todos, view} = snapshots([], nil, %{})
      model = MainMenu.model(todos, view)

      graph = MainMenu.draw_panel(Scenic.Graph.build(), model, {1668, 46}, :open_details)

      assert fill(graph, {:main_menu_row, :open_details}) == {0, 0, 0, 0}

      graph = MainMenu.draw_panel(Scenic.Graph.build(), model, {1668, 46}, :help)

      assert fill(graph, {:main_menu_row, :help}) == rgba(Theme.color(:card_hover))

      for id <- [:open_details, :edit_todo, :toggle_complete, :delete_todo, :help] do
        [row] = Scenic.Graph.get(graph, {:main_menu_row, id})
        assert row.styles.input == [:cursor_button]
      end

      assert [_] = Scenic.Graph.get(graph, :main_menu_panel)
    end

    test "the button is a pressable shape" do
      graph = MainMenu.draw_button(Scenic.Graph.build(), {1634, 9}, false)
      assert [%{styles: %{input: [:cursor_button]}}] = Scenic.Graph.get(graph, :main_menu_button)
    end
  end
end
