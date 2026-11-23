defmodule TodoMe.GUI.Widgets.TagEditorTest do
  @moduledoc """
  The tag editor's list rules and layout maths are pure, so they are tested
  as data. Its drawing and clicks are driven by spex 27 through the New TODO
  dialog (QA B-068).
  """
  use ExUnit.Case, async: true

  alias TodoMe.GUI.Widgets.TagEditor

  # The New TODO dialog's geometry.
  @geometry %{chips_x: 178, width: 512, band_dy: 38, band_h: 84, max_rows: 3}

  test "add trims, keeps the spelling, refuses blanks and appends no repeat" do
    assert TagEditor.add(["home"], "  Deep Work ") == {:added, ["home", "Deep Work"]}
    # QA B-138: a repeat appends nothing but still clears the field.
    assert TagEditor.add(["home"], " home ") == {:added, ["home"]}
    assert TagEditor.add(["home"], "Home") == {:added, ["home", "Home"]}
    assert TagEditor.add(["home"], "   ") == :unchanged
    assert TagEditor.add(["home"], nil) == :unchanged
  end

  test "a half-typed tag is kept on save, once" do
    assert TagEditor.with_pending(["home"], " errands ") == ["home", "errands"]
    assert TagEditor.with_pending(["home"], "home") == ["home"]
    assert TagEditor.with_pending(["home"], "") == ["home"]

    # QA Q-020: the TODO marker is dropped, Entered or pending.
    for marker <- ["todo", " TODO ", "#todo", "#TODO"] do
      assert TagEditor.add(["home"], marker) == {:added, ["home"]}
      assert TagEditor.with_pending(["home"], marker) == ["home"]
    end
  end

  # QA B-359: a save keeps the label Down lit; with none lit, the typed text.
  test "with no label lit, a save keeps the typed text" do
    closed = %{tag_query: nil, tag_scroll: 0, tag_highlight: nil, tag_text: " groc "}
    assert TagEditor.pending(closed, []) == " groc "

    pending = TagEditor.pending(closed, ["home"])
    assert TagEditor.with_pending(["home"], pending) == ["home", "groc"]
  end

  # QA B-113: two lines pasted into the one-line Tags field.
  test "a pasted newline becomes a space, so a label is one line" do
    assert TagEditor.add([], "two\nlines") == {:added, ["two lines"]}
    assert TagEditor.add([], " a \r\n b \n") == {:added, ["a b"]}
    assert TagEditor.add(["two lines"], "two\nlines") == {:added, ["two lines"]}
    assert TagEditor.with_pending([], "half\ntyped") == ["half typed"]
  end

  test "remove takes out one chip" do
    assert TagEditor.remove(["a", "b", "c"], "b") == ["a", "c"]
  end

  test "the band moves down and gives up height as chip rows wrap" do
    assert TagEditor.extra_rows(@geometry, ["a"]) == 0
    assert TagEditor.band_dy(@geometry, ["a"]) == 38
    assert TagEditor.band_h(@geometry, ["a"]) == 84

    # 146px chips (16 characters and " x", measured since QA B-217): two fit
    # beside the field, the rest wrap three a row.
    tags = for n <- 1..5, do: String.duplicate("x", 15) <> "#{n}"
    assert TagEditor.extra_rows(@geometry, tags) == 1
    assert TagEditor.band_dy(@geometry, tags) == 38 + 28
    # The room is 84 - 28 + 8 = 64; the band takes the two whole rows of it
    # (T-131 A2, new-todo spec ticket 5 (e)).
    assert TagEditor.band_h(@geometry, tags) == 6 + 2 * 26
  end

  # T-131 A2 (QA 061202, new-todo spec ticket 5 (e)): the band was the room
  # the host gave it, so with one row of chosen chips it was 64 high and the
  # third row of labels showed its tops for 6 px under the band's edge.
  test "the band is a whole number of label rows tall, in any room" do
    # Rooms 20..31 are below one row (6 + 26 = 32): no host gives one (New
    # TODO's least is 56, the editor's 84), but the band must still be one
    # whole row there, overhanging the room rather than drawing none.
    for room <- 20..200, extra <- [0, 1] do
      tags =
        if extra == 0, do: ["a"], else: for(n <- 1..5, do: String.duplicate("x", 15) <> "#{n}")

      geometry = %{@geometry | band_h: room}
      band_h = TagEditor.band_h(geometry, tags)
      given = if extra == 0, do: room, else: room - 28 + 8

      assert rem(band_h - 6, 26) == 0, "room #{given}: band #{band_h}"
      assert band_h >= 6 + 26
      assert band_h <= max(given, 6 + 26)
      assert band_h + 26 > given
    end
  end

  # QA B-372: the dialog in a short window squeezes the band by 28px, and a
  # third chip row left it 8px, a sliver of one label row.
  test "a squeezed band gives up a chip row before its one row of labels" do
    squeezed = %{@geometry | band_h: 84 - 28}
    tags = for n <- 1..30, do: String.duplicate("y", 20) <> "#{n}"
    assert TagEditor.extra_rows(squeezed, tags) == 1
    # One whole row of labels: 6 above the bubble, 4 below it (T-131 A2).
    assert TagEditor.band_h(squeezed, tags) == 6 + 26
    assert TagEditor.extra_rows(%{@geometry | band_h: 82}, tags) == 2
  end

  # QA B-218: "+N more" was 8px a character + 22 beside measured chips.
  test "the +N more chip is measured like the chips beside it" do
    tags = for n <- 1..30, do: String.duplicate("y", 20) <> "#{n}"
    graph = TagEditor.draw_chips(Scenic.Graph.build(), tags, @geometry, {0, 0})

    [%{data: {width, 22, _radius}}] = Scenic.Graph.get(graph, :tag_more)
    [more] = for %{data: "+" <> _ = text} <- Map.values(graph.primitives), do: text

    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    assert width == trunc(FontMetrics.width(more, 12, metrics)) + 17
  end

  # The cap itself, apart from the room: two rows of chips and the rest on
  # "+N more" (reviewer 064801's nit on T-131 A2a).
  test "chip rows stop at max_rows" do
    tags = for n <- 1..30, do: String.duplicate("y", 20) <> "#{n}"
    assert TagEditor.extra_rows(%{@geometry | max_rows: 2}, tags) == 1
  end

  # T-131 A2b: a closed band has no "+N more" pill to press. (An open one
  # reads the vocabulary from the app's PubSub, which `--no-start` lacks:
  # spex 356 drives the pill.)
  test "a closed band has no pill scroll" do
    closed = %{tag_query: nil, tag_scroll: 0, tag_highlight: nil}
    assert TagEditor.more_press(closed, [], @geometry) == nil
  end

  test "a closed band offers nothing and highlights nothing" do
    closed = %{tag_query: nil, tag_scroll: 0, tag_highlight: nil}
    assert TagEditor.suggestions(closed, []) == []
    assert TagEditor.highlighted(closed, []) == nil
    assert TagEditor.move_highlight(closed, [], @geometry, 1) == closed
  end

  # QA B-256: `FontMetrics.shorten/5` cuts at a character, so a chip cut
  # just after a space read "…the car …", a gap before the "…".
  test "a chip cut at a space has no gap before its …" do
    tag = "a very long tag about the car registration and the insurance paper at the office"

    for width <- 300..700//2 do
      geometry = %{@geometry | width: width}
      graph = TagEditor.draw_chips(Scenic.Graph.build(), [tag], geometry, {0, 0})
      [chip] = for %{data: "a very" <> _ = text} <- Map.values(graph.primitives), do: text

      refute chip =~ ~r/\s… x$/u, "a #{width} px editor's chip reads #{inspect(chip)}"
    end
  end
end
