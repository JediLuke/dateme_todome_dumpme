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
  # A row's tag chips start this far right of its title, past the status pill.
  @tags_dx 110
  # A tree row (QA B-165): each level indents the caret, title and second
  # line, and the caret's slot sits right of the checkbox, which stays put
  # so a tick lands at the same x at every depth.
  @indent 20
  @caret_width 16
  # A board card beside the details pane is ≈158 px wide: its title keeps at
  # least this much, the `n/m` pill moving down to the second line when it
  # must, and there the status gives way to the date, since the column already
  # names it (QA B-087, B-128). Narrower still (≈90 px, a 1000 px window with
  # the pane open) the priority badge would leave the title nothing, so it
  # moves down to the second line's right end, and what doesn't fit there is
  # dropped (QA B-233).
  @min_title 48

  @doc """
  Adds a card to `graph`.

  Options: `:tidbit`, `:frame`, `:variant` (`:row` | `:card`), `:selected?`
  (open in details), `:cursor?` (keyboard cursor), `:hover?`. A list row
  in the tree also takes `:depth`, `:caret` (`:none` | `:collapsed` |
  `:expanded`; a caret is the shape `{:todo_caret, uuid}`), `:muted?` (an
  ancestor drawn only for a match below it) and `:note` ("2 subtasks
  hidden"), which takes the "↳ parent" badge's place. `:waiting` is how many
  open blockers the TODO waits on (QA B-275): an open TODO draws "waiting on
  N" after its status. `:wait_loop?` (a tree row's) adds "↻ loop" there: a
  stored loop of waits was broken at this TODO to order its siblings.
  """
  def draw(graph, %{tidbit: %Memelex.TidBit{} = tidbit, frame: frame} = opts) do
    variant = Map.get(opts, :variant, :row)
    selected? = Map.get(opts, :selected?, false)
    cursor? = Map.get(opts, :cursor?, false)
    hover? = Map.get(opts, :hover?, false)
    # Subtask dressing, computed by the pane (relationships live outside the
    # tidbit): `{done, total}` when this TODO has children; the parent's
    # title when it is a child.
    subtask_progress = Map.get(opts, :subtask_progress)
    parent_title = Map.get(opts, :parent_title)
    waiting = waiting_label(Map.get(opts, :waiting), tidbit, Map.get(opts, :wait_loop?, false))
    # Where the caret, title and second line start: a board card has no tree.
    left = if variant == :row, do: row_left(Map.get(opts, :depth, 0)), else: @check_width
    badge = Map.get(opts, :note) || if(parent_title, do: "\u21b3 " <> parent_title)
    pill_line = pill_line(subtask_progress, tidbit, frame, variant, left)
    priority = Query.int_priority(tidbit)
    priority_line = priority_line(priority, frame, variant, left)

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
        |> caret(Map.get(opts, :caret, :none), tidbit, frame, left)
        |> title(tidbit, frame, variant, pill_line == :title, left, Map.get(opts, :muted?, false))
        |> title_pill(pill_line, subtask_progress, tidbit, frame, variant)
        |> parent_badge(badge, tidbit, frame, variant, left, waiting)
        |> title_priority(if(priority_line == :title, do: priority), frame, variant)
        |> secondary_line(
          tidbit,
          frame,
          variant,
          left,
          second_pill(pill_line, subtask_progress),
          if(priority_line == :second, do: priority),
          waiting
        )
      end,
      translate: frame.pin.point
    )
  end

  @doc """
  A card's fill: the open TODO's `selected`, which neither the cursor nor
  the pointer repaints; else the cursor's, else the hover's, else the plain
  card's (DESIGN.md "Hover, cursor and open, together"). The list pane
  re-fills a row with this when only its hover, the cursor or the open TODO
  changed (QA B-368, B-392).
  """
  def surface_fill(selected?, cursor?, hover?) do
    cond do
      selected? -> Theme.color(:selected)
      cursor? -> Theme.color(:cursor)
      hover? -> Theme.color(:card_hover)
      true -> Theme.color(:card)
    end
  end

  @doc """
  The left bar's colour: the cursor's accent, else overdue, else the
  status's. The list pane re-fills a row's `{:todo_accent, uuid}` bar with
  this when only the cursor moved (QA B-392).
  """
  def accent_color(tidbit, cursor?) do
    cond do
      cursor? -> Theme.color(:accent)
      Dates.overdue?(tidbit) and not terminal?(tidbit) -> Theme.color(:overdue)
      true -> Theme.status_color(Colors.effective_status(tidbit))
    end
  end

  @doc "Where a list row's title starts at `depth` in the tree."
  def row_left(depth), do: @check_width + @caret_width + depth * @indent

  # The open TODO is a `selected` fill, the cursor a left bar (on whatever
  # fill is under it), and the outline is never a state: every card keeps
  # its 1 px `line` (DESIGN.md "Hover, cursor and open, together").
  defp surface(graph, frame, tidbit, selected?, cursor?, hover?) do
    graph
    |> rrect({frame.size.width, frame.size.height, Theme.radius()},
      id: {:todo_card, tidbit.uuid},
      fill: surface_fill(selected?, cursor?, hover?),
      stroke: {1, Theme.color(:border)},
      input: [:cursor_button]
    )
    |> accent_bar(frame, tidbit, cursor?)
  end

  defp accent_bar(graph, frame, tidbit, cursor?) do
    rect(graph, {3, frame.size.height - 8},
      id: {:todo_accent, tidbit.uuid},
      fill: accent_color(tidbit, cursor?),
      translate: {1, 4}
    )
  end

  defp terminal?(tidbit) do
    Colors.effective_status(tidbit) in ["done", "cancelled"]
  end

  # Titles are ellipsised to the space actually available, so a long title
  # cannot run under the priority badge (`DEEP_DIVE.md` D16).
  # "2/4" beside the priority badge: this TODO has children, and this many
  # are done. Flat-list decision 2026-08-30 — the pill and the badge are the
  # entire hierarchy UI in the list.
  defp title_pill(graph, :title, progress, tidbit, frame, variant),
    do: subtask_pill(graph, progress, pill_x(tidbit, frame, variant), Theme.space(:sm))

  defp title_pill(graph, _elsewhere, _progress, _tidbit, _frame, _variant), do: graph

  defp second_pill(:second, progress), do: progress
  defp second_pill(_line, _progress), do: nil

  defp subtask_pill(graph, {done, total}, x, top) do
    graph
    |> rrect({@badge_width, 18, Theme.radius()},
      fill: Theme.color(:surface_raised),
      stroke: {1, Theme.color(:border)},
      translate: {x, top}
    )
    |> text("#{done}/#{total}",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: if(done == total, do: Theme.color(:success), else: Theme.color(:text_muted)),
      text_align: :center,
      translate: {x + @badge_width / 2, top + 13}
    )
  end

  # Which line the `n/m` pill takes: beside the priority badge, unless on a
  # narrow board card that would leave the title nothing (QA B-087).
  defp pill_line(nil, _tidbit, _frame, _variant, _left), do: nil
  defp pill_line(_progress, _tidbit, _frame, :row, _left), do: :title

  defp pill_line(_progress, tidbit, frame, :card, left) do
    if title_room(tidbit, frame, :card, true, left) >= @min_title, do: :title, else: :second
  end

  # The title's width: the card less the badge slots right of it. A row keeps
  # the priority's slot even when it is empty, so pills line up down the list;
  # a board card gives an empty slot to the pill, or to the title.
  defp title_room(tidbit, frame, variant, pill?, left) do
    pill_slot = if pill?, do: @badge_width + Theme.space(:sm), else: 0
    frame.size.width - left - priority_slot(tidbit, frame, variant, left) - pill_slot -
      Theme.space(:md)
  end

  # The width the priority takes at the title line's right end. A row keeps a
  # badge's slot, so its marks line up down the list; a board card's mark is
  # plain text, and takes only its own width: "P1" in a whole slot cut "Buy
  # flour" to "Buy…" with ≈40 px to spare (Merlinex F-093).
  defp priority_slot(_tidbit, _frame, :row, _left), do: @badge_width + Theme.space(:sm)

  defp priority_slot(tidbit, frame, :card, left) do
    if priority_slot?(tidbit, frame, :card, left),
      do: mark_slot(Query.int_priority(tidbit)),
      else: 0
  end

  defp mark_slot(priority),
    do: text_width(PriorityBadge.label(priority), Theme.font_size(:small)) + Theme.space(:sm)

  # A row's mark is centred in its slot; a card's ends `:sm` from the edge.
  defp title_priority(graph, priority, frame, :row) do
    PriorityBadge.draw(graph, %{
      priority: priority,
      at: {frame.size.width - @badge_width - Theme.space(:sm), Theme.space(:sm)}
    })
  end

  defp title_priority(graph, priority, frame, :card) do
    PriorityBadge.draw(graph, %{
      priority: priority,
      right: {frame.size.width - Theme.space(:sm), Theme.space(:sm)}
    })
  end

  defp priority_slot?(_tidbit, _frame, :row, _left), do: true

  defp priority_slot?(tidbit, frame, :card, left),
    do: priority_line(Query.int_priority(tidbit), frame, :card, left) == :title

  # Which line the priority badge takes: the title's, unless a board card is
  # too narrow to leave the title `@min_title` beside it (QA B-233).
  defp priority_line(_priority, _frame, :row, _left), do: :title
  defp priority_line(nil, _frame, :card, _left), do: nil

  defp priority_line(priority, frame, :card, left) do
    room = frame.size.width - left - mark_slot(priority) - Theme.space(:md)
    if room >= @min_title, do: :title, else: :second
  end

  defp pill_x(tidbit, frame, variant) do
    frame.size.width - priority_slot(tidbit, frame, variant, @check_width) -
      (@badge_width + Theme.space(:sm))
  end

  # "↳ parent title" on a child row, at the right end of the secondary line.
  # On a row that line also carries the date label, so the badge ends left of
  # it: at a fixed x the two were drawn over each other, and a long parent was
  # cut mid-word with no "…" (QA B-082). It keeps clear of the tag chips the
  # row draws, not of their whole 40% band: on a deep, tagless row the band
  # left "2 more levels" 75 px (QA B-204).
  defp parent_badge(graph, nil, _tidbit, _frame, _variant, _left, _waiting), do: graph

  defp parent_badge(graph, badge, tidbit, frame, variant, left, waiting) do
    size = Theme.font_size(:small)
    width = frame.size.width

    right =
      case variant == :row and Dates.cue(tidbit, not terminal?(tidbit)) do
        {_kind, label} -> width - Theme.space(:sm) - text_width(label, size) - Theme.space(:md)
        _no_date_beside -> width - @badge_width - Theme.space(:md)
      end

    available =
      case variant do
        :row ->
          min(width * 0.3, right - tags_end(tidbit, frame, left, waiting) - Theme.space(:sm))

        :card ->
          width * 0.5
      end

    shown = shorten(badge, available, size)

    # A badge cut to its first letter ("↳…", "d…") says nothing, and drawn
    # right-aligned it reached back over the last chip (QA B-288): leave it
    # out. The caret, the dimming and a drop's outline still say it.
    if available <= 0 or shown == String.first(badge) <> "…" do
      graph
    else
      text(graph, shown,
        font: Theme.font_name(),
        font_size: size,
        fill: Theme.color(:text_muted),
        text_align: :right,
        translate: {right, title_baseline(frame, variant) + 16}
      )
    end
  end

  # The `n/m` pill takes a second badge slot left of the priority badge, so a
  # title on a parent stops short of both; it ran under the pill (QA B-082).
  defp title(graph, tidbit, frame, variant, pill?, left, muted?) do
    size = if variant == :row, do: Theme.font_size(:body), else: Theme.font_size(:label)
    available = title_room(tidbit, frame, variant, pill?, left)

    text_fill =
      if terminal?(tidbit) or muted?, do: Theme.color(:text_muted), else: Theme.color(:text)

    text(graph, shorten(tidbit.title || "Untitled", available, size),
      font: Theme.font_name(),
      font_size: size,
      fill: text_fill,
      translate: {left, title_baseline(frame, variant)}
    )
  end

  # ▸ or ▾ in the slot left of the title. The hit box is the slot's full
  # height, drawn after the row's rectangle so it, not the row, takes the
  # press: the last-drawn primitive with `input:` wins.
  defp caret(graph, :none, _tidbit, _frame, _left), do: graph

  defp caret(graph, caret, tidbit, frame, left) do
    x = left - @caret_width
    {cx, cy} = {x + @caret_width / 2 - 1, frame.size.height / 2 - 4}

    points =
      case caret do
        :collapsed -> {{cx - 3, cy - 5}, {cx - 3, cy + 5}, {cx + 4, cy}}
        :expanded -> {{cx - 5, cy - 3}, {cx + 5, cy - 3}, {cx, cy + 4}}
      end

    graph
    |> rect({@caret_width + 2, frame.size.height},
      id: {:todo_caret, tidbit.uuid},
      fill: :clear,
      input: [:cursor_button],
      translate: {x - 2, 0}
    )
    |> triangle(points, fill: Theme.color(:text_muted))
  end

  defp title_baseline(frame, :row), do: frame.size.height / 2 + 2
  defp title_baseline(_frame, :card), do: 22

  # Tags, dates and status share the second line; on a narrow board card there
  # is only room for the status and the date, and a pill or priority badge
  # moved down from the title line. Right to left: the priority badge, the
  # date (without its "due " if that is what it takes), the pill, then the
  # status if it still fits; each gives way to the ones right of it, and none
  # runs past the card's edges (QA B-233).
  defp secondary_line(graph, tidbit, frame, variant, left, pill, priority, waiting) do
    y = frame.size.height - Theme.space(:md)
    status = Colors.effective_status(tidbit)
    right = frame.size.width - Theme.space(:sm)

    priority_x = if priority && right - @badge_width >= left, do: right - @badge_width
    date_right = if priority_x, do: priority_x - Theme.space(:sm), else: right
    cue = fit_cue(Dates.cue(tidbit, not terminal?(tidbit)), date_right - left)

    date_left =
      case cue do
        {_kind, label} -> date_right - text_width(label, Theme.font_size(:small))
        nil -> nil
      end

    pill_x =
      if pill,
        do: (date_left || date_right + Theme.space(:sm)) - Theme.space(:sm) - @badge_width

    {pill, pill_x} = if pill && pill_x < left, do: {nil, nil}, else: {pill, pill_x}
    taken_from = pill_x || date_left || priority_x || right

    status_fits? =
      variant == :row or status == nil or
        left + 14 + text_width(Status.label(status), Theme.font_size(:small)) +
          Theme.space(:sm) <= taken_from

    # A board card keeps "waiting on N" only where it fits after the status;
    # the Blocked column it is drawn in already says it waits.
    waiting =
      if waiting &&
           (variant == :row or
              (status_fits? and
                 waiting_end(status, left, waiting) <= taken_from - Theme.space(:sm))),
         do: waiting

    graph
    |> then(fn g ->
      if status_fits?,
        do:
          StatusPill.draw(g, %{status: status, label: Status.label(status), at: {left, y - 10}}),
        else: g
    end)
    |> waiting_badge(waiting, status, left, y)
    |> tags(tidbit, frame, variant, left, waiting)
    |> then(fn g -> if pill, do: subtask_pill(g, pill, pill_x, y - 13), else: g end)
    |> date_label(cue, date_right, y)
    |> PriorityBadge.draw(%{priority: priority_x && priority, at: {priority_x, y - 13}})
  end

  # A date too wide for `room` drops its "due "/"overdue " prefix, then
  # itself: the accent bar still shows an overdue TODO (QA B-233).
  defp fit_cue(nil, _room), do: nil

  defp fit_cue({kind, label} = cue, room) do
    size = Theme.font_size(:small)
    short = label |> String.split(" ") |> List.last()

    cond do
      text_width(label, size) <= room -> cue
      text_width(short, size) <= room -> {kind, short}
      true -> nil
    end
  end

  # "waiting on 2", in the Blocked colour, after the status pill: this TODO
  # waits on that many open blockers (QA B-275, U-011's "⛓ waiting on 2"; the
  # UI font has no ⛓). A finished TODO draws none, as the board files it under
  # its own status. "↻ loop" follows on the TODO whose waits Default ignored
  # to break a loop that reached the memex from elsewhere (U-011), whatever
  # its status, since its row is placed as if it waited on nothing there.
  defp waiting_label(n, tidbit, loop?) do
    waits = if is_integer(n) and n > 0 and not terminal?(tidbit), do: "waiting on #{n}"

    case Enum.reject([waits, if(loop?, do: "\u21bb loop")], &is_nil/1) do
      [] -> nil
      parts -> Enum.join(parts, "  ")
    end
  end

  defp waiting_badge(graph, nil, _status, _left, _y), do: graph

  defp waiting_badge(graph, label, status, left, y) do
    text(graph, label,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.status_color("blocked"),
      translate: {waiting_x(status, left), y}
    )
  end

  defp waiting_x(nil, left), do: left

  defp waiting_x(status, left),
    do: left + 14 + text_width(Status.label(status), Theme.font_size(:small)) + Theme.space(:md)

  defp waiting_end(status, left, label),
    do: waiting_x(status, left) + text_width(label, Theme.font_size(:small))

  defp tags(graph, _tidbit, _frame, :card, _left, _waiting), do: graph

  defp tags(graph, tidbit, frame, :row, left, waiting) do
    TagsRow.draw(graph, %{
      tags: tidbit.tags,
      at: {tags_x(tidbit, left, waiting), frame.size.height - Theme.space(:lg)},
      max_width: tags_max_width(tidbit, frame, left, waiting)
    })
  end

  # A row's tag chips start at one x down the list, unless a "waiting on N"
  # after the status runs past it.
  defp tags_x(_tidbit, left, nil), do: left + @tags_dx

  defp tags_x(tidbit, left, waiting) do
    status = Colors.effective_status(tidbit)
    max(left + @tags_dx, waiting_end(status, left, waiting) + Theme.space(:md))
  end

  # Where a row's tag chips end: right of the status pill when it has none.
  defp tags_end(tidbit, frame, left, waiting) do
    tags_x(tidbit, left, waiting) +
      TagsRow.drawn_width(tidbit.tags, tags_max_width(tidbit, frame, left, waiting))
  end

  # The chips' band is 40% of the row from their usual x, and ends short of
  # the date label. A "waiting on N" that pushes them right takes from the
  # band rather than moving its end: a band that moved with them ran over the
  # date (QA B-287).
  defp tags_max_width(tidbit, frame, left, waiting) do
    size = Theme.font_size(:small)
    right = frame.size.width - Theme.space(:sm)

    date_left =
      case Dates.cue(tidbit, not terminal?(tidbit)) do
        {_kind, label} -> right - text_width(label, size)
        nil -> right
      end

    band_end = min(left + @tags_dx + frame.size.width * 0.4, date_left - Theme.space(:md))
    max(band_end - tags_x(tidbit, left, waiting), 0)
  end

  defp date_label(graph, cue, right, y) do
    # The action date is the due date, else the planned one; a card that
    # called a planned date "due" claimed a deadline (QA B-046). Today's
    # deadline stands out too, and a week plan reads as the week (B-080).
    case cue do
      nil ->
        graph

      {kind, label} ->
        fill =
          case kind do
            :overdue -> Theme.color(:overdue)
            :today -> Theme.color(:accent)
            _later -> Theme.color(:text_muted)
          end

        text(graph, label,
          font: Theme.font_name(),
          font_size: Theme.font_size(:small),
          fill: fill,
          text_align: :right,
          translate: {right, y}
        )
    end
  end

  defp shorten(title, available, size) when available > 0 do
    %{metrics: metrics} = Theme.font(size)

    # `FontMetrics.shorten/5` keeps room for its "…" even when the text
    # fits, so a title exactly as wide as its room lost its last letter
    # (QA B-384).
    fits? = FontMetrics.width(title, size, metrics) <= available

    case not fits? and FontMetrics.shorten(title, available, size, metrics, terminator: "…") do
      false -> title
      ^title -> title
      # A cut at a space read "Pay …", a gap before the "…" (QA B-241).
      shortened when is_binary(shortened) -> String.replace(shortened, ~r/\s+…$/u, "…")
      _unmeasurable -> title
    end
  end

  # No room at all still draws a letter and "…", never the whole title past
  # the card's edge (QA B-233).
  defp shorten(title, _available, _size), do: String.slice(title, 0, 1) <> "…"

  defp text_width(text, size) do
    %{metrics: metrics} = Theme.font(size)
    FontMetrics.width(text, size, metrics)
  end
end
