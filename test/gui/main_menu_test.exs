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

  defp labels(model), do: Enum.map(model.rows, &label/1)

  defp label(:divider), do: :divider
  defp label(%{kind: :theme, mode: mode}), do: {:day_night, mode}
  defp label(row), do: row.label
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
             "APPEARANCE",
             {:day_night, :night},
             "Time zone",
             :divider,
             "Keyboard shortcuts"
           ]

    assert for(%{key: key} <- model.rows, do: key) ==
             ["enter", "e", "space", "x", "System clock", "?"]

    assert live(model) == [
             :open_details,
             :edit_todo,
             :toggle_complete,
             :delete_todo,
             :theme,
             :time_zone,
             :help
           ]
  end

  test "with no cursor the heading says so and only Keyboard shortcuts is live" do
    {todos, view} = snapshots([], nil, %{})
    model = MainMenu.model(todos, view)

    assert model.heading == "NO TODO HIGHLIGHTED"
    assert live(model) == [:theme, :time_zone, :help]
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
    assert live(model) == [:theme, :time_zone, :help]
  end

  describe "time zone (T-97 part 2)" do
    alias TodoMe.Core.Clock

    test "the Time zone row prints the zone in force at its right" do
      {todos, view} = snapshots([], nil, %{})
      todos = Map.put(todos, :time_zone, "Pacific/Honolulu")
      row = Enum.find(MainMenu.model(todos, view).rows, &match?(%{id: :time_zone}, &1))

      assert row.label == "Time zone"
      assert row.key == "Pacific/Honolulu"
      assert row.kind == :zones
    end

    test "the zone list is the system clock then every zone, the one in force ticked" do
      zones = MainMenu.zone_rows("Europe/Berlin")

      assert Enum.map(zones, & &1.zone) == [:system | Clock.zones()]
      assert hd(zones).label == "System clock"
      assert for(%{ticked?: true, zone: zone} <- zones, do: zone) == ["Europe/Berlin"]

      assert for(%{ticked?: true, zone: zone} <- MainMenu.zone_rows(:system), do: zone) == [
               :system
             ]
    end

    test "the list is capped at the room it is given, in whole rows, and scrolls inside it" do
      rows = MainMenu.zone_rows(:system)
      full = 32 * length(rows)

      assert MainMenu.zone_list_height(rows, 2000) == full
      # 300 holds nine whole rows: the cap snaps down to them, so no
      # position shows a strip or a cut row (shell spec §7 item 5).
      assert MainMenu.zone_list_height(rows, 300) == 288
      assert MainMenu.zone_list_height(rows, 554) == 544

      # It never scrolls past its first row or its last.
      assert MainMenu.clamp_zone_scroll(rows, 300, -50) == 0
      assert MainMenu.clamp_zone_scroll(rows, 300, 10_000) == full - 288
      assert rem(MainMenu.clamp_zone_scroll(rows, 300, 10_000), MainMenu.row_height()) == 0
      assert MainMenu.clamp_zone_scroll(rows, 2000, 40) == 0
    end

    test "a point picks the zone drawn under it, after scrolling" do
      rows = MainMenu.zone_rows(:system)
      # The list's top-right corner at {1000, 46}: 240 wide, so from x 760.
      assert MainMenu.zone_at(rows, {1000, 46}, 300, 0, {800, 46 + 5}) == :system

      assert MainMenu.zone_at(rows, {1000, 46}, 300, 0, {800, 46 + 32 + 5}) ==
               Enum.at(Clock.zones(), 0)

      assert MainMenu.zone_at(rows, {1000, 46}, 300, 64, {800, 46 + 5}) ==
               Enum.at(Clock.zones(), 1)

      # Outside it, or below its cap, nothing.
      assert MainMenu.zone_at(rows, {1000, 46}, 300, 0, {700, 60}) == nil
      assert MainMenu.zone_at(rows, {1000, 46}, 300, 0, {800, 46 + 289}) == nil
    end

    test "the zone list draws each visible zone as a pressable shape and a check on the one in force" do
      rows = MainMenu.zone_rows("Pacific/Honolulu")
      full = 32 * length(rows)
      graph = MainMenu.draw_zone_list(Scenic.Graph.build(), rows, {1000, 46}, full, 0, nil)

      for %{zone: zone} <- rows do
        assert [%{styles: %{input: [:cursor_button]}}] =
                 Scenic.Graph.get(graph, {:main_menu_zone, zone})
      end

      assert [_] = Scenic.Graph.get(graph, :main_menu_zone_list)
      assert [_] = Scenic.Graph.get(graph, :main_menu_zone_check)

      # Capped and scrolled to the end, the first rows are not drawn at all,
      # and the rows drawn fill the panel to its top: no empty strip.
      graph =
        MainMenu.draw_zone_list(Scenic.Graph.build(), rows, {1000, 46}, 300, full - 288, nil)

      assert Scenic.Graph.get(graph, {:main_menu_zone, :system}) == []
      assert [_] = Scenic.Graph.get(graph, {:main_menu_zone, "Pacific/Honolulu"})

      tops =
        for %{zone: zone} <- rows,
            [row] <- [Scenic.Graph.get(graph, {:main_menu_zone, zone})],
            do: elem(row.transforms.translate, 1)

      assert length(tops) == 9
      assert Enum.min(tops) == 46
    end
  end

  describe "Day / Night (T-53 part 3c)" do
    alias TodoMe.GUI.Theme

    test "the control shows the mode in force, under the heading APPEARANCE" do
      {todos, view} = snapshots([], nil, %{theme: :day})
      model = MainMenu.model(todos, view)
      assert %{kind: :theme, mode: :day} = Enum.find(model.rows, &match?(%{kind: :theme}, &1))

      {todos, view} = snapshots([], nil, %{})

      assert Enum.any?(
               MainMenu.model(todos, view).rows,
               &match?(%{kind: :theme, mode: :night}, &1)
             )
    end

    test "each segment is a pressable shape; the mode in force is filled `card`" do
      {todos, view} = snapshots([], nil, %{theme: :night})
      model = MainMenu.model(todos, view)
      graph = MainMenu.draw_panel(Scenic.Graph.build(), model, {1668, 46}, nil)

      [night] = Scenic.Graph.get(graph, {:main_menu_theme, :night})
      [day] = Scenic.Graph.get(graph, {:main_menu_theme, :day})
      assert night.styles.input == [:cursor_button]
      assert day.styles.input == [:cursor_button]
      {r, g, b} = Theme.color(:card)
      assert night.styles.fill == {:color, {:color_rgba, {r, g, b, 255}}}
      assert day.styles.fill == {:color, {:color_rgba, {0, 0, 0, 0}}}
    end

    test "the pointer over a segment names it, and the row lights nothing else" do
      {todos, view} = snapshots([], nil, %{})
      model = MainMenu.model(todos, view)
      graph = MainMenu.draw_panel(Scenic.Graph.build(), model, {1668, 46}, nil)

      for mode <- [:day, :night] do
        [%{transforms: %{translate: {x, y}}, data: {w, h, _r}}] =
          Scenic.Graph.get(graph, {:main_menu_theme, mode})

        assert MainMenu.row_at(model, {1668, 46}, {x + w / 2, y + h / 2}) == {:theme, mode}
      end

      # Right of the control, in its row: nothing.
      assert MainMenu.row_at(model, {1668, 46}, {1660, 46 + 26 + 4 * 32 + 9 + 26 + 20}) == nil
    end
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

    test "with the zone list open Time zone is `selected` and the row under the pointer hovers" do
      {todos, view} = snapshots([], nil, %{})
      model = MainMenu.model(todos, view)

      assert MainMenu.lit_rows(true, :help) == [{:open, :time_zone}, :help]
      assert MainMenu.lit_rows(true, nil) == [{:open, :time_zone}]
      assert MainMenu.lit_rows(false, :help) == [:help]
      assert MainMenu.lit_rows(false, nil) == []

      graph =
        MainMenu.draw_panel(
          Scenic.Graph.build(),
          model,
          {1668, 46},
          MainMenu.lit_rows(true, :help)
        )

      # Shell spec §3's table: the open parent reads apart from a hovered row.
      assert fill(graph, {:main_menu_row, :time_zone}) == rgba(Theme.color(:selected))
      assert fill(graph, {:main_menu_row, :help}) == rgba(Theme.color(:card_hover))
      assert fill(graph, {:main_menu_row, :open_details}) == {0, 0, 0, 0}
      refute Theme.color(:selected) == Theme.color(:card_hover)
    end

    test "the pointer on Time zone with its list open leaves it `selected`" do
      {todos, view} = snapshots([], nil, %{})
      model = MainMenu.model(todos, view)

      graph =
        MainMenu.draw_panel(
          Scenic.Graph.build(),
          model,
          {1668, 46},
          MainMenu.lit_rows(true, :time_zone)
        )

      assert fill(graph, {:main_menu_row, :time_zone}) == rgba(Theme.color(:selected))
    end

    test "the button is a pressable shape" do
      graph = MainMenu.draw_button(Scenic.Graph.build(), {1634, 9}, false)
      assert [%{styles: %{input: [:cursor_button]}}] = Scenic.Graph.get(graph, :main_menu_button)
    end
  end

  describe "the panels on card (T-176)" do
    alias TodoMe.GUI.Theme

    # DESIGN.md "Menu": the open list is `card`, one step above the page, so
    # Day · Night's `surface` track shows in it (DF-006). `panel` is the
    # page's `surface`.
    test "the menu's panel and the zone list fill card, outlined in line" do
      {r, g, b} = Theme.color(:card)
      card = {:color, {:color_rgba, {r, g, b, 255}}}
      {lr, lg, lb} = Theme.color(:border)
      line = {1, {:color, {:color_rgba, {lr, lg, lb, 255}}}}
      refute Theme.color(:card) == Theme.color(:surface)

      {todos, view} = snapshots([], nil, %{})
      model = MainMenu.model(todos, view)
      graph = MainMenu.draw_panel(Scenic.Graph.build(), model, {1668, 46}, nil)

      assert [%{styles: %{fill: ^card, stroke: ^line}}] =
               Scenic.Graph.get(graph, :main_menu_panel)

      rows = MainMenu.zone_rows(:system)
      graph = MainMenu.draw_zone_list(Scenic.Graph.build(), rows, {1000, 46}, 300, 0, nil)

      assert [%{styles: %{fill: ^card, stroke: ^line}}] =
               Scenic.Graph.get(graph, :main_menu_zone_list)
    end
  end
end
