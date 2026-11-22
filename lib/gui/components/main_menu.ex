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

  alias TodoMe.GUI.{Commands, Keymap, Theme}

  @typedoc "A row: a command, its label, the key printed at its right."
  @type row :: %{
          kind: :command,
          id: atom(),
          label: String.t(),
          key: String.t(),
          enabled?: boolean()
        }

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
  that TODO is done. Keyboard shortcuts comes last, after a divider.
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

    %{heading: heading(context, named), rows: rows ++ [:divider, help]}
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

  @doc "The menu button's side: it is square."
  def button_size, do: @button

  @doc "The open menu's width; its right edge sits on the button's."
  def width, do: @width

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
        Scenic.Primitives.circle(graph, @dot, fill: dots, translate: {x + mid + dx, y + mid})
      end)
    end)
  end

  @doc "The open menu's height for a model."
  def height(%{rows: rows}),
    do: @heading_h + Enum.sum(Enum.map(rows, &row_height/1)) + Theme.space(:xs)

  @doc """
  The open menu, its top-right corner at `{right, top}`. The panel itself is
  pressable (`:main_menu_panel`) so a press on the heading or a divider is
  not a press outside; each row is `{:main_menu_row, id}`. A disabled row is
  drawn `text_faint` and never lit, however `hover` names it.
  """
  def draw_panel(graph, model, {right, top}, hover) do
    left = right - @width
    size = Theme.font_size(:small)

    graph =
      graph
      |> Scenic.Primitives.rect({@width, height(model)},
        id: :main_menu_panel,
        input: [:cursor_button],
        fill: Theme.color(:panel),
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
        {:hit, %{enabled?: true, id: id}} -> id
        _ -> nil
      end
    end
  end

  defp row_height(:divider), do: @divider_h
  defp row_height(_row), do: @row_h

  defp draw_row(graph, :divider, left, y, _hover) do
    inset = Theme.space(:sm)
    mid = y + div(@divider_h, 2)

    Scenic.Primitives.line(graph, {{left + inset, mid}, {left + @width - inset, mid}},
      stroke: {1, Theme.color(:border)}
    )
  end

  defp draw_row(graph, row, left, y, hover) do
    size = Theme.font_size(:small)
    lit? = row.enabled? and hover == row.id
    label = Theme.color(if row.enabled?, do: :text, else: :text_faint)
    key = Theme.color(if row.enabled?, do: :text_muted, else: :text_faint)
    baseline = y + @row_h / 2 + size * 0.36

    graph
    |> Scenic.Primitives.rect({@width - 2, @row_h},
      id: {:main_menu_row, row.id},
      input: [:cursor_button],
      fill: if(lit?, do: Theme.color(:card_hover), else: :clear),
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
      translate: {left + @width - 12, baseline}
    )
  end

  # Plex Mono advances 0.6 em, so a cut is arithmetic (DESIGN.md "Type").
  defp cut(text, width, size) do
    room = trunc(width / (size * 0.6))
    if String.length(text) <= room, do: text, else: String.slice(text, 0, room - 1) <> "…"
  end
end
