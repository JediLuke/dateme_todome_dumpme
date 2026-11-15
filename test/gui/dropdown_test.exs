defmodule TodoMe.GUI.Widgets.DropdownTest do
  @moduledoc """
  The dropdown's arithmetic, which the parent trusts and cannot see.

  `option_at/2` has to agree with where `draw_overlay/2` put the rows. They
  are separate functions over the same constants, so a change to one that
  misses the other means clicks land on the wrong option — the kind of defect
  that looks like "the dropdown picks the item below the one I chose".
  """
  use ExUnit.Case, async: true

  alias TodoMe.GUI.Widgets.Dropdown

  @items [{"Alpha", :a}, {"Beta", :b}, {"Gamma", :c}]

  defp opts(overrides \\ []) do
    Keyword.merge([id: :test, items: @items, selected: :a, at: {100, 200}, width: 150], overrides)
  end

  describe "option_at/2 opening downward" do
    test "the first row starts one pixel below the control" do
      # control 200..232, gap at 233, first row 233..265
      assert Dropdown.option_at(opts(), {150, 234}) == 0
      assert Dropdown.option_at(opts(), {150, 264}) == 0
    end

    test "each later row is one row height further down" do
      assert Dropdown.option_at(opts(), {150, 266}) == 1
      assert Dropdown.option_at(opts(), {150, 298}) == 2
    end

    test "above the list and below the last row are both nothing" do
      assert Dropdown.option_at(opts(), {150, 210}) == nil
      assert Dropdown.option_at(opts(), {150, 400}) == nil
    end

    test "outside the control's width is nothing, however right the height is" do
      assert Dropdown.option_at(opts(), {99, 240}) == nil
      assert Dropdown.option_at(opts(), {251, 240}) == nil
      assert Dropdown.option_at(opts(), {150, 240}) == 0
    end
  end

  describe "option_at/2 opening upward" do
    test "the last row sits just above the control" do
      up = opts(direction: :up)
      # list occupies 199 - 96 = 103 .. 199; last row 167..199
      assert Dropdown.option_at(up, {150, 198}) == 2
      assert Dropdown.option_at(up, {150, 104}) == 0
    end

    test "the control itself is not one of its own options" do
      assert Dropdown.option_at(opts(direction: :up), {150, 210}) == nil
    end
  end

  describe "value_at/2" do
    test "returns the value, not the label" do
      assert Dropdown.value_at(@items, 0) == :a
      assert Dropdown.value_at(@items, 2) == :c
    end

    test "an index past the end is nil rather than a crash" do
      assert Dropdown.value_at(@items, 3) == nil
      assert Dropdown.value_at([], 0) == nil
    end
  end

  describe "direction_for/3" do
    test "opens downward when the rows fit below" do
      assert Dropdown.direction_for(100, 3, 800) == :down
    end

    test "opens upward when they would run off the bottom" do
      # The priority ladder is eleven rows: 11 * 32 = 352px of list.
      assert Dropdown.direction_for(700, 11, 800) == :up
    end

    test "the boundary case fits rather than flipping early" do
      # y + 32 + 1 + 3*32 == 800 exactly
      assert Dropdown.direction_for(671, 3, 800) == :down
      assert Dropdown.direction_for(672, 3, 800) == :up
    end

    # B-051: in a 600px window the details pane is ~466 high and the
    # priority control sits at 164, so eleven rows fit neither way.
    test "fitting neither way, the list is pinned inside the room, over the control" do
      assert Dropdown.direction_for(164, 11, 466) == {:at, 466 - 352}
      opts = opts(at: {100, 164}, items: Enum.map(0..10, &{"P#{&1}", &1}))
      opts = Keyword.put(opts, :direction, Dropdown.direction_for(164, 11, 466))
      assert Dropdown.option_at(opts, {150, 466 - 352 + 1}) == 0
      assert Dropdown.option_at(opts, {150, 465}) == 10
    end

    test "a list taller than the whole room starts at the top" do
      assert Dropdown.direction_for(100, 11, 300) == {:at, 0}
    end
  end

  describe "over_control?/2" do
    test "the control box and only the control box" do
      assert Dropdown.over_control?(opts(), {100, 200})
      assert Dropdown.over_control?(opts(), {250, 232})
      refute Dropdown.over_control?(opts(), {99, 210})
      refute Dropdown.over_control?(opts(), {251, 210})
      refute Dropdown.over_control?(opts(), {150, 233})
      refute Dropdown.over_control?(opts(), {150, 199})
    end
  end

  describe "drawing" do
    test "a closed control is always the same three primitives" do
      closed = Dropdown.draw_control(Scenic.Graph.build(), opts())
      open = Dropdown.draw_control(Scenic.Graph.build(), opts(open?: true))

      # Component keys follow primitive position, so an open control that
      # emitted a different number of primitives would shift every component
      # after it and make Scenic stop and restart them.
      assert count_primitives(closed) == count_primitives(open)
    end

    test "the overlay draws nothing at all when given nil" do
      graph = Scenic.Graph.build()
      assert Dropdown.draw_overlay(graph, nil) == graph
    end

    test "the overlay is the list and nothing else — dismissal is the capture's job" do
      base = Scenic.Graph.build()
      overlay = Dropdown.draw_overlay(base, opts())

      # A rect and a label per option, plus the list background. No scrim:
      # the parent holds an input capture while open, which both closes on
      # any outside press and keeps the app underneath from reacting.
      assert count_primitives(overlay) - count_primitives(base) == length(@items) * 2 + 1
    end
  end

  # QA B-256: `FontMetrics.shorten/5` cuts at a character, so a squeezed
  # control cut just after a space read "Due date …", a gap before the "…".
  test "a label cut at a space has no gap before its …" do
    items = [{"Due date (soonest first)", :due}]

    for width <- 40..260//2 do
      graph =
        Dropdown.draw_control(
          Scenic.Graph.build(),
          opts(items: items, selected: :due, width: width)
        )

      [label] =
        for %{module: Scenic.Primitive.Text, data: text} <- Map.values(graph.primitives),
            do: text

      refute label =~ ~r/\s…$/u, "a #{width} px control reads #{inspect(label)}"
    end
  end

  # The Sort box at 1680: 20 glyphs of 16 px IBM Plex Mono are 192 px, in
  # 220 - 8 - 18 + 1 = 195 px of room (QA B-384).
  test "a label that fits its room is drawn whole, and a longer one is cut" do
    label = fn text ->
      graph =
        Dropdown.draw_control(
          Scenic.Graph.build(),
          opts(items: [{text, :sort}], selected: :sort, width: 220)
        )

      [label] =
        for %{module: Scenic.Primitive.Text, data: drawn} <- Map.values(graph.primitives),
            do: drawn

      label
    end

    assert label.("Priority (low first)") == "Priority (low first)"
    assert label.("Priority (high first)") == "Priority (high firs…"
  end

  defp count_primitives(%Scenic.Graph{primitives: primitives}), do: map_size(primitives)
end
