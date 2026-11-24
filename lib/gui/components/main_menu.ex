defmodule TodoMe.GUI.Components.MainMenu do
  @moduledoc """
  The one menu behind the band's three dots (T-97, shell spec §2 "The menu"
  and "The menu button"; DESIGN.md "Menu").

  It replaces the four icon menus. This module is TodoMe's own, not a contrib
  widget: every behaviour it needs (a heading row, key hints, rows greyed
  with no hover, later a wheel-scrolled zone list) is new to contrib's
  IconMenu and Dropdown, which Quillex shares (on T-97, 20261122-123601).

  `model/2` is what the menu holds, as data, from the two snapshots: the
  heading naming the TODO its rows act on, then the rows. The rows run the
  same commands as their keys (`Commands.actions/2`), so a row is live
  exactly when its key would do something, and the menu can't disagree with
  the keyboard (QA B-042).
  """

  alias TodoMe.Core.Clock
  alias TodoMe.GUI.{Commands, Keymap, Theme}

  @typedoc """
  A row: a command, its label, the key printed at its right; or the
  APPEARANCE heading, or the Day / Night control with the mode in force.
  """
  @type row ::
          %{
            kind: :command | :zones,
            id: atom(),
            label: String.t(),
            key: String.t(),
            enabled?: boolean()
          }
          | %{kind: :heading, label: String.t()}
          | %{kind: :theme, id: :theme, mode: :night | :day, enabled?: true}

  @type model :: %{heading: String.t(), rows: [row() | :divider]}

  # The rows acting on the TODO the heading names, in the spec's order.
  @todo_rows [
    {:open_details, "Open", "enter"},
    {:edit_todo, "Edit", "e"},
    {:toggle_complete, "Mark done", "space"},
    {:delete_todo, "Delete…", "x"}
  ]

  @doc """
  The menu's heading and rows for these snapshots.

  The heading names the TODO the rows act on, in capitals: the cursor's TODO
  in the list and the board ("NO TODO HIGHLIGHTED" without one), the TODO
  open in the details pane in the calendar ("NO TODO OPEN"), as the keys
  enter, e, space and x act there (Q-109 b). "Mark done" reads "Reopen" when
  that TODO is done. Then APPEARANCE with the Day / Night control and Time
  zone; Keyboard shortcuts comes last, after a divider.
  """
  @spec model(map(), map()) :: model()
  def model(todos, view) do
    context = Keymap.context(view, todos)
    named = named_todo(context)

    rows =
      Enum.map(@todo_rows, fn {id, label, key} ->
        %{
          kind: :command,
          id: id,
          label: row_label(id, label, named),
          key: key,
          enabled?: Commands.actions(id, context) != []
        }
      end)

    help = %{kind: :command, id: :help, label: "Keyboard shortcuts", key: "?", enabled?: true}

    %{
      heading: heading(context, named),
      rows: rows ++ [:divider] ++ appearance(view) ++ [zone_row(todos), :divider, help]
    }
  end

  # The heading APPEARANCE, then Day / Night (shell spec §2 "The menu"). The
  # spec moves it into the band at 1200 wide and over (T-99); until that
  # lands the menu is its only place, so it is drawn at every width.
  defp appearance(view) do
    [
      %{kind: :heading, label: "APPEARANCE"},
      %{kind: :theme, id: :theme, mode: Map.get(view, :theme, :night), enabled?: true}
    ]
  end

  # Time zone, the zone in force printed where a key would be; a press opens
  # the zone list beside the menu (shell spec §2 "The menu", T-97 part 2).
  defp zone_row(todos) do
    zone = Map.get(todos, :time_zone, :system)
    %{kind: :zones, id: :time_zone, label: "Time zone", key: Clock.label(zone), enabled?: true}
  end

  @typedoc "A zone in the list: `:system` or a zone name, ticked when in force."
  @type zone_row :: %{zone: :system | String.t(), label: String.t(), ticked?: boolean()}

  @doc "The zone list: the system clock, then every zone, the one in force ticked."
  @spec zone_rows(:system | String.t()) :: [zone_row()]
  def zone_rows(current) do
    for zone <- [:system | Clock.zones()],
        do: %{zone: zone, label: Clock.label(zone), ticked?: zone == current}
  end

  defp named_todo(%{mode: :calendar} = context), do: find(context, context.selected_uuid)
  defp named_todo(context), do: find(context, context.cursor)

  defp find(_context, nil), do: nil
  defp find(context, uuid), do: Enum.find(context.all, &(&1.uuid == uuid))

  defp heading(_context, %{title: title}), do: String.upcase(title)
  defp heading(%{mode: :calendar}, nil), do: "NO TODO OPEN"
  defp heading(_context, nil), do: "NO TODO HIGHLIGHTED"

  defp row_label(:toggle_complete, _label, %{status: "done"}), do: "Reopen"
  defp row_label(_id, label, _named), do: label

  # ── drawing ──────────────────────────────────────────────────────────────
  #
  # Pure graph builders; the host owns the presses (AGENTS.md: `id:` and
  # `input:` on shapes, never a group). DESIGN.md "Menu button" and "Menu".

  @button 34
  @width 300
  @heading_h 26
  @row_h 32
  @divider_h 9
  @dot 2
  @zone_width 240
  @zone_gap 4
  # Day / Night (DESIGN.md "Segmented control"): 36 high on a 3 inset, 14
  # padding either side of a label; its row leaves 4 above and below.
  @theme_modes [{"Day", :day}, {"Night", :night}]
  @segment_pad 14
  @segment_inset 3
  @theme_margin 4

  @doc "The menu button's side: it is square."
  def button_size, do: @button

  @doc "The open menu's width; its right edge sits on the button's."
  def width, do: @width

  @doc "A row's height, in the menu and in the zone list: the wheel moves one a notch."
  def row_height, do: @row_h

  @doc """
  The rows lit: the one under the pointer (its id), and Time zone while its
  list is open (`{:open, :time_zone}`), which is drawn `selected` rather than
  `card_hover` so the open parent reads apart from a hovered row (shell spec
  §3's table, §7 item 5: the other rows still hover with it open).
  """
  def lit_rows(zone_list?, hover) do
    open = if zone_list?, do: [{:open, :time_zone}], else: []
    Enum.uniq(open ++ List.wrap(hover))
  end

  @doc """
  The three-dot button at `{x, y}`, its id `:main_menu_button`. `lit?` (hover
  or open) fills it `card_hover` and draws the dots `text`.
  """
  def draw_button(graph, {x, y}, lit?) do
    dots = Theme.color(if lit?, do: :text, else: :text_muted)
    mid = @button / 2

    graph
    |> Scenic.Primitives.rect({@button, @button},
      id: :main_menu_button,
      input: [:cursor_button],
      fill: if(lit?, do: Theme.color(:card_hover), else: :clear),
      translate: {x, y}
    )
    |> then(fn graph ->
      Enum.reduce([-7, 0, 7], graph, fn dx, graph ->
        Scenic.Primitives.circle(graph, @dot,
          id: :main_menu_dot,
          fill: dots,
          translate: {x + mid + dx, y + mid}
        )
      end)
    end)
  end

  @doc "The open menu's height for a model."
  def height(%{rows: rows}),
    do: @heading_h + Enum.sum(Enum.map(rows, &row_height/1)) + Theme.space(:xs)

  @doc """
  The open menu, its top-right corner at `{right, top}`. The panel itself is
  pressable (`:main_menu_panel`) so a press on the heading or a divider is
  not a press outside; each row is `{:main_menu_row, id}`. `lit` is the id
  or the ids lit, an open parent as `{:open, id}` (`lit_rows/2`). A
  disabled row is drawn `text_faint` and never lit, however `lit` names it.
  """
  def draw_panel(graph, model, {right, top}, lit) do
    hover = List.wrap(lit)
    left = right - @width
    size = Theme.font_size(:small)

    graph =
      graph
      |> Scenic.Primitives.rect({@width, height(model)},
        id: :main_menu_panel,
        input: [:cursor_button],
        # `card`, one step above the page it opens over, so Day · Night's
        # `surface` track shows in it (DESIGN.md "Menu", T-176).
        fill: Theme.color(:card),
        stroke: {1, Theme.color(:border)},
        translate: {left, top}
      )
      |> Scenic.Primitives.text(cut(model.heading, @width - 24, size),
        font: Theme.font_name(),
        font_size: size,
        fill: Theme.color(:text_muted),
        translate: {left + 12, top + @heading_h / 2 + size * 0.36}
      )

    {graph, _y} =
      Enum.reduce(model.rows, {graph, top + @heading_h}, fn row, {graph, y} ->
        {draw_row(graph, row, left, y, hover), y + row_height(row)}
      end)

    graph
  end

  @doc """
  The live row under `{px, py}` for a panel whose top-right corner is
  `{right, top}`, or nil: what the pointer would light. A disabled row,
  the heading and a divider light nothing.
  """
  def row_at(model, {right, top}, {px, py}) do
    if px < right - @width or px >= right do
      nil
    else
      model.rows
      |> Enum.reduce_while(top + @heading_h, fn row, y ->
        h = row_height(row)

        cond do
          py >= y and py < y + h -> {:halt, {:hit, row}}
          true -> {:cont, y + h}
        end
      end)
      |> case do
        {:hit, %{kind: :theme}} -> theme_segment_at({right - @width, top}, model, px)
        {:hit, %{enabled?: true, id: id}} -> id
        _ -> nil
      end
    end
  end

  # The Day / Night segment under `px` as `{:theme, mode}`, or nil.
  defp theme_segment_at({left, _top}, _model, px) do
    Enum.find_value(theme_segments(left), fn {mode, _label, x, width} ->
      if px >= x and px < x + width, do: {:theme, mode}
    end)
  end

  # Each segment as `{mode, label, x, width}`, for a panel whose left is `left`.
  defp theme_segments(left) do
    {segments, _x} =
      Enum.map_reduce(@theme_modes, left + 12 + @segment_inset, fn {label, mode}, x ->
        width = round(String.length(label) * Theme.font_size(:label) * 0.6) + @segment_pad * 2
        {{mode, label, x, width}, x + width}
      end)

    segments
  end

  # ── the zone list ────────────────────────────────────────────────────────
  #
  # Beside the menu: 240 wide, its right edge 4 left of the menu's left, the
  # same top. `max_h` is the room the host gives it (the window less the
  # band, the status bar and 8); taller than that, it scrolls by `scroll`
  # pixels and draws only the rows inside it (shell spec §2).

  @doc "The zone list's width."
  def zone_width, do: @zone_width

  @doc "The zone list's top-right corner, for a menu whose top-right is `{right, top}`."
  def zone_corner({right, top}), do: {right - @width - @zone_gap, top}

  @doc """
  The zone list's height: every row, or as many whole rows as `max_h` holds
  when they don't fit. Whole rows and a wheel that moves a row a notch mean
  no position shows an empty strip or a cut row (shell spec §7 item 5).
  """
  def zone_list_height(rows, max_h),
    do: min(length(rows) * @row_h, div(trunc(max_h), @row_h) * @row_h)

  @doc "`scroll` held between the first row and the last one in view."
  def clamp_zone_scroll(rows, max_h, scroll) do
    most = length(rows) * @row_h - zone_list_height(rows, max_h)
    scroll |> max(0) |> min(max(most, 0))
  end

  @doc "The zone drawn under `{px, py}`, or nil."
  def zone_at(rows, {right, top}, max_h, scroll, {px, py}) do
    height = zone_list_height(rows, max_h)

    if px >= right - @zone_width and px < right and py >= top and py < top + height do
      case Enum.at(rows, div(trunc(py - top + scroll), @row_h)) do
        %{zone: zone} -> zone
        nil -> nil
      end
    end
  end

  @doc """
  The zone list, its top-right corner at `{right, top}`, `max_h` high at
  most and scrolled by `scroll`. The panel is `:main_menu_zone_list`, each
  zone `{:main_menu_zone, zone}`; the zone in force carries a drawn check
  (`:main_menu_zone_check`: the font has no check mark). A row cut by the
  list's edge is not drawn, so nothing is pressable outside it.
  """
  def draw_zone_list(graph, rows, {right, top}, max_h, scroll, hover) do
    left = right - @zone_width
    height = zone_list_height(rows, max_h)
    size = Theme.font_size(:small)

    graph =
      Scenic.Primitives.rect(graph, {@zone_width, height},
        id: :main_menu_zone_list,
        input: [:cursor_button],
        fill: Theme.color(:card),
        stroke: {1, Theme.color(:border)},
        translate: {left, top}
      )

    rows
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {row, i}, graph ->
      y = top + i * @row_h - scroll

      if y < top or y + @row_h > top + height do
        graph
      else
        baseline = y + @row_h / 2 + size * 0.36

        graph
        |> Scenic.Primitives.rect({@zone_width - 2, @row_h},
          id: {:main_menu_zone, row.zone},
          input: [:cursor_button],
          fill: if(hover == row.zone, do: Theme.color(:card_hover), else: :clear),
          translate: {left + 1, y}
        )
        |> Scenic.Primitives.text(row.label,
          font: Theme.font_name(),
          font_size: size,
          fill: Theme.color(:text),
          translate: {left + 32, baseline}
        )
        |> draw_check(row.ticked?, {left + 12, y + @row_h / 2})
      end
    end)
  end

  defp draw_check(graph, false, _at), do: graph

  defp draw_check(graph, true, {x, y}) do
    Scenic.Primitives.path(
      graph,
      [:begin, {:move_to, x, y}, {:line_to, x + 4, y + 4}, {:line_to, x + 11, y - 5}],
      id: :main_menu_zone_check,
      stroke: {2, Theme.color(:text)}
    )
  end

  defp row_height(:divider), do: @divider_h
  defp row_height(%{kind: :heading}), do: @heading_h
  defp row_height(%{kind: :theme}), do: Theme.height(:control) + @theme_margin * 2
  defp row_height(_row), do: @row_h

  defp draw_row(graph, :divider, left, y, _hover) do
    inset = Theme.space(:sm)
    mid = y + div(@divider_h, 2)

    Scenic.Primitives.line(graph, {{left + inset, mid}, {left + @width - inset, mid}},
      stroke: {1, Theme.color(:border)}
    )
  end

  defp draw_row(graph, %{kind: :heading, label: label}, left, y, _hover) do
    size = Theme.font_size(:small)

    Scenic.Primitives.text(graph, label,
      font: Theme.font_name(),
      font_size: size,
      fill: Theme.color(:text_muted),
      translate: {left + 12, y + @heading_h / 2 + size * 0.36}
    )
  end

  # The track, then one shape per segment carrying its own id and input (a
  # group is never hit-tested), the mode in force filled `card`; an off
  # segment under the pointer draws its label `text` (as the view switch).
  defp draw_row(graph, %{kind: :theme, mode: current}, left, y, hover) do
    height = Theme.height(:control)
    top = y + @theme_margin
    seg_h = height - @segment_inset * 2
    size = Theme.font_size(:label)
    segments = theme_segments(left)
    {_mode, _label, last_x, last_w} = List.last(segments)

    graph =
      Scenic.Primitives.rrect(
        graph,
        {last_x + last_w + @segment_inset - (left + 12), height, Theme.radius()},
        fill: Theme.color(:surface),
        translate: {left + 12, top}
      )

    Enum.reduce(segments, graph, fn {mode, label, x, width}, graph ->
      on? = mode == current

      graph
      |> Scenic.Primitives.rrect({width, seg_h, Theme.radius()},
        id: {:main_menu_theme, mode},
        fill: if(on?, do: Theme.color(:card), else: :clear),
        input: [:cursor_button],
        translate: {x, top + @segment_inset}
      )
      |> Scenic.Primitives.text(label,
        font: Theme.font_name(),
        font_size: size,
        fill: Theme.color(if(on? or {:theme, mode} in hover, do: :text, else: :text_muted)),
        text_align: :center,
        translate: {x + width / 2, top + height / 2 + size * 0.36}
      )
    end)
  end

  defp draw_row(graph, row, left, y, hover) do
    size = Theme.font_size(:small)
    label = Theme.color(if row.enabled?, do: :text, else: :text_faint)
    key = Theme.color(if row.enabled?, do: :text_muted, else: :text_faint)
    baseline = y + @row_h / 2 + size * 0.36

    graph
    |> Scenic.Primitives.rect({@width - 2, @row_h},
      id: {:main_menu_row, row.id},
      input: [:cursor_button],
      fill: row_fill(row, hover),
      translate: {left + 1, y}
    )
    |> Scenic.Primitives.text(row.label,
      font: Theme.font_name(),
      font_size: size,
      fill: label,
      translate: {left + 12, baseline}
    )
    |> Scenic.Primitives.text(row.key,
      font: Theme.font_name(),
      font_size: size,
      fill: key,
      text_align: :right,
      translate: {left + @width - 12 - key_inset(row), baseline}
    )
    |> draw_triangle(row, {left + @width - 12, y + @row_h / 2}, key)
  end

  defp row_fill(%{enabled?: false}, _lit), do: :clear

  defp row_fill(row, lit) do
    cond do
      {:open, row.id} in lit -> Theme.color(:selected)
      row.id in lit -> Theme.color(:card_hover)
      true -> :clear
    end
  end

  # Time zone's list opens to the menu's left: a 5 × 8 triangle pointing
  # there, right of the zone (shell spec §2), drawn since the font has none.
  defp key_inset(%{kind: :zones}), do: 5 + Theme.space(:sm)
  defp key_inset(_row), do: 0

  defp draw_triangle(graph, %{kind: :zones}, {right, mid}, fill) do
    Scenic.Primitives.triangle(graph, {{right, mid - 4}, {right, mid + 4}, {right - 5, mid}},
      fill: fill
    )
  end

  defp draw_triangle(graph, _row, _at, _fill), do: graph

  # Plex Mono advances 0.6 em, so a cut is arithmetic (DESIGN.md "Type").
  defp cut(text, width, size) do
    room = trunc(width / (size * 0.6))
    if String.length(text) <= room, do: text, else: String.slice(text, 0, room - 1) <> "…"
  end
end
