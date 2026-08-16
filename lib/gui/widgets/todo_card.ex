defmodule TodoMe.GUI.Widgets.TodoCard do
  @moduledoc """
  Draws one TODO — a wide row in the list, a narrow card on the board.

  **Pure `draw/2`, no process.** Pass 1 made every card a component, which
  meant ~200 processes for a board and a fresh set of them on every snapshot
  (`DEEP_DIVE.md` D3/D14). A card needs no state and no lifecycle: it needs to
  be clickable, and Scenic gives a primitive that for free through `input:`.
  The pane owns the click, matched on the primitive's id.

  The card's *background rectangle* carries `{:todo_card, uuid}` and the
  checkbox's carries `{:todo_check, uuid}`, so a pane routes clicks by
  identity rather than by hit-testing rectangles — the ~130 lines of pixel
  arithmetic that merlinex paid for not doing this.

  The id and `input:` go on the rectangle rather than the enclosing group
  because `Scenic.Primitive.Group` implements no `contains_point?/2`: a group
  is never a hit target, so a card whose group carried the input silently
  ignored every click. `todo_app`'s `TodoItem` puts them on its rects for the
  same reason.

  A pane that draws these must **not** `request_input(:cursor_button)`: the
  primitives already request it, and doing both delivers every click twice
  (documented in todo_app's root scene).
  """

  import Scenic.Primitives

  alias TodoMe.Core.{Colors, Dates, Query, Status}
  alias TodoMe.GUI.Theme
  alias TodoMe.GUI.Widgets.{CheckBox, PriorityBadge, StatusPill, TagsRow}

  @badge_width 46
  @check_width 34

  @doc """
  Adds a card to `graph`.

  Options: `:tidbit`, `:frame`, `:variant` (`:row` | `:card`), `:selected?`
  (open in details), `:cursor?` (keyboard cursor), `:hover?`.
  """
  def draw(graph, %{tidbit: %Memelex.TidBit{} = tidbit, frame: frame} = opts) do
    variant = Map.get(opts, :variant, :row)
    selected? = Map.get(opts, :selected?, false)
    cursor? = Map.get(opts, :cursor?, false)
    hover? = Map.get(opts, :hover?, false)

    group(
      graph,
      fn g ->
        g
        |> surface(frame, tidbit, selected?, cursor?, hover?)
        |> CheckBox.draw(%{
          checked?: Colors.effective_status(tidbit) == "done",
          at: {Theme.space(:sm), frame.size.height / 2 - 8},
          id: {:todo_check, tidbit.uuid}
        })
        |> title(tidbit, frame, variant)
        |> PriorityBadge.draw(%{
          priority: Query.int_priority(tidbit),
          at: {frame.size.width - @badge_width - Theme.space(:sm), Theme.space(:sm)}
        })
        |> secondary_line(tidbit, frame, variant)
      end,
      translate: frame.pin.point
    )
  end

  # The cursor is a filled row plus a left bar; selection is an outline. They
  # are different channels on purpose — the keyboard cursor and the TODO open
  # in the details pane are different things and are often on different rows.
  defp surface(graph, frame, tidbit, selected?, cursor?, hover?) do
    fill =
      cond do
        cursor? -> Theme.color(:cursor)
        hover? -> Theme.color(:card_hover)
        true -> Theme.color(:card)
      end

    stroke =
      cond do
        selected? -> {2, Theme.color(:selected)}
        true -> {1, Theme.color(:border)}
      end

    graph
    |> rrect({frame.size.width, frame.size.height, Theme.radius()},
      id: {:todo_card, tidbit.uuid},
      fill: fill,
      stroke: stroke,
      input: [:cursor_button]
    )
    |> accent_bar(frame, tidbit, cursor?)
  end

  defp accent_bar(graph, frame, tidbit, cursor?) do
    color =
      cond do
        cursor? -> Theme.color(:accent)
        Dates.overdue?(tidbit) and not terminal?(tidbit) -> Theme.color(:overdue)
        true -> Theme.status_color(Colors.effective_status(tidbit))
      end

    rect(graph, {3, frame.size.height - 8},
      fill: color,
      translate: {1, 4}
    )
  end

  defp terminal?(tidbit) do
    Colors.effective_status(tidbit) in ["done", "cancelled"]
  end

  # Titles are ellipsised to the space actually available, so a long title
  # cannot run under the priority badge (`DEEP_DIVE.md` D16).
  defp title(graph, tidbit, frame, variant) do
    size = if variant == :row, do: Theme.font_size(:body), else: Theme.font_size(:label)
    available = frame.size.width - @check_width - @badge_width - Theme.space(:lg)
    text_fill = if terminal?(tidbit), do: Theme.color(:text_muted), else: Theme.color(:text)

    text(graph, shorten(tidbit.title || "Untitled", available, size),
      font: Theme.font_name(),
      font_size: size,
      fill: text_fill,
      translate: {@check_width, title_baseline(frame, variant)}
    )
  end

  defp title_baseline(frame, :row), do: frame.size.height / 2 + 2
  defp title_baseline(_frame, :card), do: 22

  # Tags, dates and status share the second line; on a narrow board card there
  # is only room for the status and the date.
  defp secondary_line(graph, tidbit, frame, variant) do
    y = frame.size.height - Theme.space(:md)
    status = Colors.effective_status(tidbit)

    graph
    |> StatusPill.draw(%{status: status, label: Status.label(status), at: {@check_width, y - 10}})
    |> tags(tidbit, frame, variant)
    |> date_label(tidbit, frame, y)
  end

  defp tags(graph, _tidbit, _frame, :card), do: graph

  defp tags(graph, tidbit, frame, :row) do
    TagsRow.draw(graph, %{
      tags: tidbit.tags,
      at: {@check_width + 110, frame.size.height - Theme.space(:lg)},
      max_width: frame.size.width * 0.4
    })
  end

  defp date_label(graph, tidbit, frame, y) do
    case Dates.action_date(tidbit) |> Dates.to_date() do
      nil ->
        graph

      %Date{} = date ->
        overdue? = Dates.overdue?(tidbit) and not terminal?(tidbit)
        prefix = if overdue?, do: "overdue ", else: "due "
        fill = if overdue?, do: Theme.color(:overdue), else: Theme.color(:text_muted)

        text(graph, prefix <> Date.to_iso8601(date),
          font: Theme.font_name(),
          font_size: Theme.font_size(:small),
          fill: fill,
          text_align: :right,
          translate: {frame.size.width - Theme.space(:sm), y}
        )
    end
  end

  defp shorten(title, available, size) when available > 0 do
    %{metrics: metrics} = Theme.font(size)

    case FontMetrics.shorten(title, available, size, metrics, terminator: "…") do
      shortened when is_binary(shortened) -> shortened
      _unmeasurable -> title
    end
  end

  defp shorten(title, _available, _size), do: title
end
