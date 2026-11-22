defmodule TodoMe.GUI.Widgets.TagEditor do
  @moduledoc """
  The tag field's chips and label band, shared by every host that edits a
  TODO's labels (QA B-068).

  A pure module, like the cards' `draw/2`, not a component: a component
  would be a second capture layer under a host that already requests `:key`
  and `:cursor_scroll`. The host keeps the `:tag_field` TextField, its focus
  and Tab ring, and the clicks on `{:tag_remove, tag}`,
  `{:tag_suggestion, tag}` and `:tag_new` (the "+ new tag" row, whose label
  is `new_label/2` at the press); this module does the layout, the drawing
  and the arithmetic.

  The host's state carries the editor's UI keys: `tag_query` (nil while the
  band is closed, the typed filter while it is open), `tag_scroll` and
  `tag_highlight` (the lit label, or nil). The chosen labels are passed in
  as `tags`.

  The geometry map places it inside the host:

    * `chips_x` — where the first chip row starts, beside the field;
    * `width` — the row and band width, from the field's left edge;
    * `band_dy` — the band's top below the field's top, with one chip row;
    * `band_h` — the room for the band with one chip row (it takes the
      whole label rows that fit);
    * `max_rows` — chip rows before the rest become "+N more".

  Every `origin` is the tag field's top-left corner.
  """

  alias Scenic.Graph
  alias TodoMe.Core.{Tags, Validate}
  alias TodoMe.GUI.Theme
  alias TodoMe.RadixCache.Sources

  # A label bubble, and the row pitch of the flow they wrap in.
  @chip_h 22
  @chip_row 26

  # Chosen-tag chips: the first row sits beside the field and further rows
  # wrap under it, pushing the label band down (B-019).
  @chip_pitch 28

  @type geometry :: %{
          chips_x: number(),
          width: number(),
          band_dy: number(),
          band_h: number(),
          max_rows: pos_integer()
        }

  # Every label on any TODO (`Core.Tags`: not the `#TODO` marker, not an ISO
  # date tag). Read lazily from the retained snapshot, so a host needs no
  # subscription of its own.
  @spec vocabulary() :: [String.t()]
  def vocabulary do
    case Scenic.PubSub.get(Sources.todos()) do
      %{all: todos} ->
        Tags.vocabulary(todos)

      _no_snapshot ->
        []
    end
  end

  @doc """
  The labels on offer: none while the band is closed. Typed text that names
  no label yet comes first, drawn as "+ new tag …" (`new_label/2`), so a
  mouse user sees it will be kept and can press it (T-101), and sees it at
  the band's first scroll however many labels match (T-131: last, it ran
  below the band's fold). Down from the field lights it first.
  """
  def suggestions(%{tag_query: nil}, _tags), do: []

  def suggestions(%{tag_query: query} = state, tags) do
    needle = String.downcase(String.trim(query))

    matches =
      vocabulary()
      |> Enum.reject(&(&1 in tags))
      |> Enum.filter(&(needle == "" or String.contains?(String.downcase(&1), needle)))

    case new_label(state, tags) do
      nil -> matches
      label -> [label | matches]
    end
  end

  @doc """
  The typed text as `add/2` would keep it, when it is no label on any TODO
  (in any spelling) and not already chosen; else nil. The band offers it as
  a new tag (T-101).
  """
  def new_label(%{tag_query: nil}, _tags), do: nil

  def new_label(%{tag_query: query}, tags) do
    with {:added, added} when added != tags <- add(tags, query),
         label = List.last(added),
         false <- known?(label, tags) do
      label
    else
      _blank_chosen_or_known -> nil
    end
  end

  defp known?(label, tags) do
    folded = String.downcase(label)
    Enum.any?(vocabulary() ++ tags, &(String.downcase(&1) == folded))
  end

  @doc """
  The label the Down/Up highlight is on, while the band still offers it,
  or nil. The highlight is the label, not its row: the vocabulary is read
  live, and another client's new label took the lit row's place, so Enter
  added a label the band never drew (QA B-389).
  """
  def highlighted(%{tag_highlight: nil}, _tags), do: nil

  def highlighted(%{tag_highlight: label} = state, tags),
    do: if(label in suggestions(state, tags), do: label)

  @doc """
  What a save keeps from the field: the label Down lit, as Enter would take
  it, else the typed text. Saving the fragment under a lit label made the
  near-duplicate B-020 was about (QA B-359).
  """
  def pending(state, tags), do: highlighted(state, tags) || state.tag_text

  @doc """
  `{:added, tags}` with `label` trimmed and appended, or `:unchanged` for a
  blank. Spelling is kept as typed (Q-004), but a pasted newline becomes a
  space: the field is one line (QA B-113). A label already chosen, or a
  spelling of the TODO marker, gives `{:added, tags}` with nothing appended.
  """
  def add(tags, label) do
    trimmed = Validate.title(label || "")

    cond do
      trimmed == "" -> :unchanged
      # Every TODO already carries the marker, so a typed `todo` is accepted
      # and dropped: the field clears and no chip appears (the user, QA Q-020).
      # A repeat clears the field the same way; left there, the next label
      # typed merged into it, "Home" + "Garden" → "HomeGarden" (QA B-138).
      trimmed in tags or Tags.marker?(trimmed) -> {:added, tags}
      true -> {:added, tags ++ [trimmed]}
    end
  end

  def remove(tags, label), do: List.delete(tags, label)

  # A tag typed but not yet Entered is in plain view in the field, so saving
  # keeps it rather than dropping it silently (QA B-018).
  def with_pending(tags, text) do
    case add(tags, text) do
      {:added, tags} -> tags
      :unchanged -> tags
    end
  end

  @doc """
  The host state with the highlight moved `step` labels (Up from the first
  returns to the typed text) and the band scrolled to keep it in view.
  """
  def move_highlight(state, tags, geometry, step) do
    labels = suggestions(state, tags)
    count = length(labels)

    index =
      case lit_index(state, labels) do
        _any when count == 0 -> nil
        nil when step > 0 -> 0
        nil -> nil
        0 when step < 0 -> nil
        index -> min(index + step, count - 1)
      end

    highlight = index && Enum.at(labels, index)

    if highlight == state.tag_highlight do
      state
    else
      scroll = scroll_to_highlight(state, tags, geometry, index)
      %{state | tag_highlight: highlight, tag_scroll: scroll}
    end
  end

  defp lit_index(%{tag_highlight: nil}, _labels), do: nil
  defp lit_index(%{tag_highlight: label}, labels), do: Enum.find_index(labels, &(&1 == label))

  # The band scrolls so the highlighted bubble's row is in view.
  defp scroll_to_highlight(state, _tags, _geometry, nil), do: state.tag_scroll

  defp scroll_to_highlight(state, tags, geometry, index) do
    %{rows: rows, band_h: band_h} = layout(state, tags, geometry)
    {_tag, _x, _w, row} = Enum.at(rows, index)
    top = row * @chip_row
    # A row's bottom as `content_height/1` counts it, so the lit row
    # lands on a whole-row offset like the wheel's (T-131 A2, spec (e)).
    bottom = top + @chip_row + 6
    max_offset = max(content_height(rows) - band_h, 0)

    cond do
      top < state.tag_scroll -> top
      bottom > state.tag_scroll + band_h -> min(bottom - band_h, max_offset)
      true -> state.tag_scroll
    end
  end

  @doc """
  The new scroll offset for a wheel event over the band, or `nil` when the
  pointer is elsewhere, the band is closed, or nothing would move.
  """
  def band_scroll(state, tags, geometry, {x, y}, {px, py}, dy) do
    %{labels: labels, rows: rows, band_h: band_h} = layout(state, tags, geometry)
    top = y + band_dy(geometry, tags)

    over? =
      labels != [] and px >= x and px <= x + geometry.width and py >= top and
        py <= top + band_h

    if over? do
      max_offset = max(content_height(rows) - band_h, 0)
      offset = state.tag_scroll - dy * @chip_row
      clamped = offset |> max(0) |> min(max_offset)
      if clamped == state.tag_scroll, do: nil, else: clamped
    else
      nil
    end
  end

  @doc """
  The new scroll offset for a press on the band's "+N more" pill
  (`:tag_band_more`), or nil while every bubble fits: down by the band's
  rows less one, whole rows like the wheel's, at least one, clamped to the
  end; at the end the pill reads "↑ top" and a press goes back to the first
  row, where "+ new tag …" is (T-131 A2b; new-todo spec ticket 5 (b), (c),
  (e)). The mouse route where the wheel does nothing (the details editor).
  """
  def more_press(state, tags, geometry) do
    case layout(state, tags, geometry) do
      %{gutter: 0} ->
        nil

      %{rows: rows, band_h: band_h} ->
        max_offset = max(content_height(rows) - band_h, 0)
        step = max(div(band_h - 6, @chip_row) - 1, 1) * @chip_row

        if state.tag_scroll >= max_offset,
          do: 0,
          else: min(state.tag_scroll + step, max_offset)
    end
  end

  @doc "Chip rows below the first: what the band gives up to the chips."
  def extra_rows(geometry, tags) do
    {chips, _hidden} = chip_layout(tags, geometry)
    chips |> Enum.map(&elem(&1, 3)) |> Enum.max(fn -> 0 end)
  end

  # The label band sits under the last row of chips and keeps its bottom
  # edge, so it gives up height rather than covering the host's controls.
  def band_dy(geometry, tags), do: geometry.band_dy + extra_rows(geometry, tags) * @chip_pitch

  # A whole number of label rows, 6 + n × `@chip_row` (n ≥ 1), the most
  # that fit the room the host gives: the room itself let the next row's
  # tops show under the band's edge (QA 061202, T-131; new-todo spec ticket
  # 5 (e)). What is left of the room stays empty below, so the host's
  # controls do not move, and the wheel's clamp is whole rows from here.
  def band_h(geometry, tags) do
    room =
      case extra_rows(geometry, tags) do
        0 -> geometry.band_h
        extra -> geometry.band_h - extra * @chip_pitch + 8
      end

    6 + max(div(room - 6, @chip_row), 1) * @chip_row
  end

  @doc """
  Chosen tags as chips beside the field, wrapping under it; clicking one
  removes it. They used to be clipped to the one row beside the field, so a
  tag that did not fit was saved unseen and could not be removed (QA
  B-019). What still does not fit after `max_rows` rows is counted on a
  final "+N more" chip; removing a chip brings the next one into view.
  """
  @spec draw_chips(Graph.t(), [String.t()], geometry(), {number(), number()}) :: Graph.t()
  def draw_chips(graph, tags, geometry, {x, y}) do
    {chips, hidden} = chip_layout(tags, geometry)

    graph =
      Enum.reduce(chips, graph, fn {tag, cx, cw, row}, g ->
        cy = y + 5 + row * @chip_pitch

        g
        |> Scenic.Primitives.rrect({cw, 22, Theme.radius()},
          id: {:tag_remove, tag},
          fill: Theme.color(:surface_raised),
          stroke: {1, Theme.color(:border)},
          input: [:cursor_button],
          translate: {x + cx, cy}
        )
        |> Scenic.Primitives.text(fit(tag, cw - 17 - measure(" x"), chips_room(geometry)) <> " x",
          font: Theme.font_name(),
          font_size: Theme.font_size(:small),
          fill: Theme.color(:text),
          translate: {x + cx + 8, cy + 15}
        )
      end)

    case {hidden, List.last(chips)} do
      {0, _last} ->
        graph

      {count, {_tag, cx, cw, row}} ->
        more = more_label(count)
        mx = x + cx + cw + 6
        cy = y + 5 + row * @chip_pitch

        # It takes a press, like the band's rect, so the host can treat it as
        # its own panel and spex can measure it (QA B-218).
        graph
        |> Scenic.Primitives.rrect({more_width(more), 22, Theme.radius()},
          id: :tag_more,
          stroke: {1, Theme.color(:border)},
          input: [:cursor_button],
          translate: {mx, cy}
        )
        |> Scenic.Primitives.text(more,
          font: Theme.font_name(),
          font_size: Theme.font_size(:small),
          fill: Theme.color(:text_muted),
          translate: {mx + 8, cy + 15}
        )
    end
  end

  @doc """
  The TiddlyWiki vocabulary as bubbles: click into the field and every label
  is on offer, typing narrows, clicking one adds it. The bubbles wrap across
  the band's width and the band clips (scissors) what does not fit, which
  the wheel then scrolls into view.

  Hosts draw it after their own controls, so it is on top of anything it
  reaches down to. Its own rect takes a press (`:tag_band`, which no host
  handles), so a press on its empty space can't fall through to a button
  drawn under it, and bubbles scrolled wholly out of it aren't drawn,
  since the scissor hides them but hit-testing would still find them
  (QA B-142).
  """
  @spec draw_band(Graph.t(), map(), [String.t()], geometry(), {number(), number()}) ::
          Graph.t()
  def draw_band(graph, state, tags, geometry, {x, y}) do
    case suggestions(state, tags) do
      [] ->
        graph

      _labels ->
        %{new: new, rows: rows, band_h: band_h, gutter: gutter} = layout(state, tags, geometry)
        top = y + band_dy(geometry, tags)

        graph
        |> Scenic.Primitives.rect({geometry.width, band_h},
          id: :tag_band,
          fill: Theme.color(:panel),
          stroke: {1, Theme.color(:accent)},
          input: [:cursor_button],
          translate: {x, top}
        )
        |> Scenic.Primitives.group(
          fn g ->
            rows
            |> Enum.with_index()
            |> Enum.filter(fn {{_tag, _cx, _cw, row}, _index} ->
              # Whole bubbles only: the row scrolled past showed its
              # bottoms under the band's top edge (T-131 A2, spec (e)).
              cy = 6 + row * @chip_row - state.tag_scroll
              cy >= 0 and cy + @chip_h <= band_h
            end)
            |> Enum.reduce(g, fn {{tag, cx, cw, row}, _index}, acc ->
              cy = 6 + row * @chip_row
              highlighted? = tag == state.tag_highlight

              acc
              |> Scenic.Primitives.rrect({cw, @chip_h, Theme.radius()},
                id: bubble_id(tag, new),
                fill: Theme.color(if highlighted?, do: :cursor, else: :surface_raised),
                stroke: {1, Theme.color(if highlighted?, do: :accent, else: :border)},
                input: [:cursor_button],
                translate: {6 + cx, cy - state.tag_scroll}
              )
              |> Scenic.Primitives.text(
                fit(bubble_text(tag, new), cw - 16, geometry.width - 12 - gutter),
                font: Theme.font_name(),
                font_size: Theme.font_size(:small),
                fill: Theme.color(:text),
                translate: {6 + cx + 8, cy - state.tag_scroll + 15}
              )
            end)
          end,
          translate: {x, top},
          scissor: {geometry.width, band_h}
        )
        |> draw_more_pill(rows, band_h, gutter, state.tag_scroll, {x + geometry.width, top})
    end
  end

  # The pinned pill in the gutter's foot, 6 from the band's right edge, its
  # top level with the last whole row's (T-131 A2b, spec ticket 5 (b)).
  # Outside the scissored group: it does not scroll, and covers no bubble.
  defp draw_more_pill(graph, _rows, _band_h, 0, _scroll, _right_top), do: graph

  defp draw_more_pill(graph, rows, band_h, _gutter, scroll, {right, top}) do
    label =
      case hidden_count(rows, band_h, scroll) do
        0 -> "↑ top"
        count -> more_label(count)
      end

    pill_w = more_width(label)
    px = right - 6 - pill_w
    py = top + band_h - 4 - @chip_h

    graph
    |> Scenic.Primitives.rrect({pill_w, @chip_h, Theme.radius()},
      id: :tag_band_more,
      fill: Theme.color(:panel),
      stroke: {1, Theme.color(:border)},
      input: [:cursor_button],
      translate: {px, py}
    )
    |> Scenic.Primitives.text(label,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {px + 8, py + 15}
    )
  end

  # The band's labels laid out as drawn: when they run past its bottom, the
  # bubbles wrap short of a right-hand gutter as wide as the "+N more" pill
  # for the count at the first scroll, plus 6; it stays while the query
  # does, so the layout does not jump as the band scrolls (T-131 A2b).
  defp layout(state, tags, geometry) do
    labels = suggestions(state, tags)
    new = new_label(state, tags)
    band_h = band_h(geometry, tags)
    full = chip_rows(labels, geometry.width - 12, new)

    if content_height(full) <= band_h do
      %{labels: labels, new: new, rows: full, band_h: band_h, gutter: 0}
    else
      first = gutter_for(full, band_h)
      # Narrower rows may hide more: a wider count keeps its own width.
      gutter = max(first, gutter_for(chip_rows(labels, geometry.width - 12 - first, new), band_h))
      rows = chip_rows(labels, geometry.width - 12 - gutter, new)
      %{labels: labels, new: new, rows: rows, band_h: band_h, gutter: gutter}
    end
  end

  defp gutter_for(rows, band_h), do: more_width(more_label(hidden_count(rows, band_h, 0))) + 6

  # Bubbles not wholly in sight below the band's bottom at `scroll`.
  defp hidden_count(rows, band_h, scroll) do
    Enum.count(rows, fn {_tag, _x, _w, row} -> 6 + row * @chip_row - scroll + @chip_h > band_h end)
  end

  # `{chips, hidden}`: each chip as `{tag, x, width, row}`, x relative to the
  # field's left edge, and how many tags are left over for "+N more".
  defp chip_layout(tags, geometry) do
    width = geometry.width

    placed =
      tags
      |> Enum.reduce({[], geometry.chips_x, 0}, fn tag, {acc, cx, row} ->
        cw = band_chip_width(tag <> " x", chips_room(geometry))
        {cx, row} = if cx + cw > width, do: {0, row + 1}, else: {cx, row}
        {[{tag, cx, cw, row} | acc], cx + cw + 6, row}
      end)
      |> elem(0)

    rows = max_rows(geometry)

    case Enum.split_with(placed, fn {_tag, _x, _w, row} -> row < rows end) do
      {visible, []} -> {Enum.reverse(visible), 0}
      {visible, hidden} -> make_room(visible, length(hidden), width)
    end
  end

  # The chip rows that still leave the band a whole row of labels (QA
  # B-372): each row below the first takes `@chip_pitch` from the band, and
  # a short window has already squeezed it (B-025), so there the third row
  # goes to "+N more" rather than shrinking the band to a sliver.
  defp max_rows(geometry) do
    fits = div(geometry.band_h + 8 - (6 + @chip_h + 6), @chip_pitch) + 1
    fits |> min(geometry.max_rows) |> max(1)
  end

  # `visible` is newest first: drop chips off the end until "+N more" fits.
  defp make_room([], hidden, _width), do: {[], hidden}

  defp make_room([{_tag, cx, cw, _row} | rest] = visible, hidden, width) do
    if cx + cw + 6 + more_width(more_label(hidden)) > width,
      do: make_room(rest, hidden + 1, width),
      else: {Enum.reverse(visible), hidden}
  end

  defp more_label(count), do: "+#{count} more"

  # Measured like the chips beside it: the 8px-a-character estimate left
  # "+N more" with twice the room on its right as on its left (QA B-218).
  defp more_width(label), do: trunc(measure(label)) + 17

  # Flow layout: `{tag, x, width, row}` for each bubble, wrapping at `max_w`.
  # A bubble may be as wide as the band: the 150px cap is for the chosen
  # chips beside the field, and in the band it cut two labels sharing a long
  # prefix to the same bubble (QA B-216).
  defp chip_rows(tags, max_w, new) do
    tags
    |> Enum.reduce({[], 0, 0}, fn tag, {acc, cx, row} ->
      cw = band_chip_width(bubble_text(tag, new), max_w)
      {cx, row} = if cx > 0 and cx + cw > max_w, do: {0, row + 1}, else: {cx, row}
      {[{tag, cx, cw, row} | acc], cx + cw + 6, row}
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  # The band's bubble for the typed text that is no label yet (T-101),
  # spelled as the chip it makes draws it: with a "#" in front, a stored
  # "#shed" and a new "shed" read the same, and "#shed" typed read "##shed"
  # (QA F-034, T-129; new-todo spec §8 ticket 5, amended 2026-11-22).
  defp bubble_text(tag, tag), do: "+ new tag " <> tag
  defp bubble_text(tag, _new), do: tag

  # That bubble's id names no label: the host reads `new_label/2` at the
  # press. Scenic sends a scene's input list only when its drawing changes,
  # and past the band's width the row draws the same cut text key after
  # key, so an id holding the label kept the one from the first keystroke
  # that overflowed, and a press stored it cut (QA F-035, T-130).
  defp bubble_id(tag, tag), do: :tag_new
  defp bubble_id(tag, _new), do: {:tag_suggestion, tag}

  defp chip_width(tag, cap), do: min(String.length(tag) * 8 + 22, cap)

  # Measured, so a long bubble's padding stays even: the 8px-a-character
  # estimate runs ≈0.8px a character wide.
  defp band_chip_width(tag, max_w), do: min(trunc(measure(tag)) + 17, max_w)

  # A chosen chip may fill the first row's room beside the field: at 150px
  # two chosen labels sharing a long prefix read the same, and a click
  # removed one you couldn't name (QA B-217).
  defp chips_room(geometry), do: geometry.width - geometry.chips_x

  defp measure(text) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    FontMetrics.width(text, size, metrics)
  end

  # A label too long for its chip's cap, cut to `available` pixels with an
  # ellipsis. It used to run past its chip, taking the × out of the chip's
  # hit area (QA B-022). Below the cap the width formula leaves room.
  defp fit(label, available, cap) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)

    # `FontMetrics.shorten/5` keeps room for its "…" even when the label
    # fits, so one exactly as wide as its room lost its last letter (QA B-384).
    with true <- chip_width(label, cap) >= cap,
         true <- FontMetrics.width(label, size, metrics) > available,
         shortened when is_binary(shortened) <-
           FontMetrics.shorten(label, available, size, metrics, terminator: "…") do
      # A cut at a space read "a very long …", a gap before the "…" (QA B-256).
      if shortened == label, do: label, else: String.replace(shortened, ~r/\s+…$/u, "…")
    else
      _fits_or_unmeasurable -> label
    end
  end

  defp content_height(rows) do
    case rows do
      [] -> 0
      rows -> (rows |> List.last() |> elem(3)) * @chip_row + @chip_row + 6
    end
  end
end
