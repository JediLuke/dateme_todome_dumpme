defmodule TodoMe.GUI.Widgets.TagsRow do
  @moduledoc """
  Tag chips for a TidBit: each tag's label in `text_muted`, spaced as a
  chip, with no box behind it (T-172).

  `#TODO` is filtered out: it is what makes a TidBit a TODO in the first
  place, so showing it on every row would be noise. Chips are clipped to the
  width they are given rather than wrapping onto a card that has no room.
  """

  import Scenic.Primitives

  alias TodoMe.GUI.Theme

  @todo_tags ["#TODO", "TODO", "#todo", "todo"]

  def draw(graph, %{tags: tags, at: {x, y}} = params) do
    max_width = Map.get(params, :max_width, 260)
    font_size = Map.get(params, :font_size, Theme.font_size(:small))

    tags
    |> chips(x, max_width, font_size)
    |> Enum.reduce(graph, fn {label, chip_x, width}, g ->
      chip(g, label, chip_x, y, width, font_size)
    end)
  end

  @doc """
  How far right of its `at` the chips `draw/2` would draw reach: 0 when it
  draws none. A neighbour on the same line can use the rest (QA B-204).
  """
  def drawn_width(tags, max_width, font_size \\ Theme.font_size(:small)) do
    case List.last(chips(tags, 0, max_width, font_size)) do
      nil -> 0
      {_label, chip_x, width} -> chip_x + width
    end
  end

  defp chips(tags, x, max_width, font_size) do
    labels =
      tags
      |> List.wrap()
      |> Enum.map(&to_string/1)
      |> Enum.reject(&(&1 in @todo_tags))

    labels
    |> Enum.with_index()
    |> Enum.reduce_while({[], x}, fn {label, index}, {acc, cursor_x} ->
      width = chip_width(label, font_size)

      cond do
        cursor_x + width <= x + max_width ->
          {:cont, {[{label, cursor_x, width} | acc], cursor_x + width + 4}}

        # A first label wider than the whole space is cut, not dropped: a
        # row that has one long label used to show none (QA B-215).
        # With labels after it, it leaves room to count them (QA B-377).
        acc == [] ->
          left = length(labels) - index - 1
          {:halt, {first_cut(label, left, cursor_x, max_width, font_size), cursor_x}}

        # A later one is cut too when it is the last and enough of it
        # fits; otherwise what is left is counted, so no label goes
        # unseen (QA B-377).
        true ->
          {:halt, {overflow(acc, Enum.drop(labels, index), x + max_width, font_size), cursor_x}}
      end
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  defp first_cut(label, 0, x, max_width, font_size), do: cut(label, x, max_width, font_size)

  defp first_cut(label, left, x, max_width, font_size) do
    plus = "+#{left}"
    plus_width = chip_width(plus, font_size)

    case cut(label, x, max_width - plus_width - 4, font_size) do
      [{_short, _x, width} = chip] -> [{plus, x + width + 4, plus_width}, chip]
      [] -> cut(label, x, max_width, font_size)
    end
  end

  # `acc` is reversed (last chip first); `right` is the space's right edge.
  defp overflow([{_l, last_x, last_w} | _] = acc, [label], right, font_size) do
    chip_x = last_x + last_w + 4

    case cut(label, chip_x, right - chip_x, font_size) do
      [{short, _x, _w} = chip] when byte_size(short) > 0 ->
        if String.length(short) >= 7, do: [chip | acc], else: more(acc, 1, right, font_size)

      _none ->
        more(acc, 1, right, font_size)
    end
  end

  defp overflow(acc, left, right, font_size), do: more(acc, length(left), right, font_size)

  # A "+N" chip after the last chip that leaves room for it.
  defp more([], _n, _right, _font_size), do: []

  defp more([{_l, last_x, last_w} | rest] = acc, n, right, font_size) do
    label = "+#{n}"
    width = chip_width(label, font_size)
    chip_x = last_x + last_w + 4

    cond do
      chip_x + width <= right -> [{label, chip_x, width} | acc]
      rest == [] -> acc
      true -> more(rest, n + 1, right, font_size)
    end
  end

  defp chip_width(label, font_size),
    do: String.length(label) * font_size * 0.62 + Theme.space(:sm)

  defp cut(label, chip_x, max_width, font_size) do
    room = trunc((max_width - Theme.space(:sm)) / (font_size * 0.62)) - 1

    if room < 1 do
      []
    else
      # A cut at a space read "deep …", a gap before the "…" (QA B-241).
      short = String.trim_trailing(String.slice(label, 0, room)) <> "…"
      [{short, chip_x, chip_width(short, font_size)}]
    end
  end

  # The chip keeps its place and width but draws no box (T-172, designer
  # 20261124-043201): a `card` fill was the resting row's own, so it showed
  # only under the pointer and on the open row. T-104 turns these into
  # `#tag` text in the row's meta.
  defp chip(graph, label, x, y, _width, font_size) do
    graph
    |> text(label,
      font: Theme.font_name(),
      font_size: font_size,
      fill: Theme.color(:text_muted),
      translate: {x + Theme.space(:xs), y + font_size + 1}
    )
  end
end
