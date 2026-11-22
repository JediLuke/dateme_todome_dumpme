defmodule TodoMe.GUI.Widgets.Dropdown do
  @moduledoc """
  A select control — filter, sort, status and priority.

  **Pure `draw/2`, no process**, for the same reasons as `TodoCard` and one
  more. `ScenicWidgets.SpareParts.LukesDropDown`, which this replaces:

  * **crashed on hover.** It captures `[:cursor_button, :cursor_pos]` while
    open, but Scenic also delivers `:cursor_enter` to a primitive that
    requested `:cursor_button`, and it has no clause for it. Moving the mouse
    onto the filter dropdown killed the GenServer with

        (FunctionClauseError) no function clause matching in
        ScenicWidgets.SpareParts.LukesDropDown.handle_input/3
        {:cursor_enter, {165.0, 6.0}}, :_dropbox_btn_

    A pure widget has no `handle_input/3` to be missing a clause from: the
    parent matches on ids and falls through on everything else.

  * **was a process per dropdown**, six of them, each a child that Scenic
    starts and stops as its parent's graph changes.

  It also lived in `spare_parts/`, which is the upstream repo saying what it
  is. This belongs in `scenic-widget-contrib` once a second consumer proves
  the shape.

  ## Why the drawing is split in two

  Scenic keys a component child by its *name*, which follows the primitive's
  position in the graph. On `push_graph` it sends `{:_update_, param, opts}`
  to children whose key survives and only stops the ones that genuinely went
  away (`Scenic.Scene`, "start the components that need to be started"). So a
  full re-render is free — as long as the primitives before a child do not
  change in number. Draw a variable-length option list inline and every
  component after it shifts key, which Scenic reads as *stop that one, start
  a new one*: the exact churn this widget exists to remove.

  So `draw_control/2` always emits the same three primitives, and the open
  list goes in through `draw_overlay/2`, which a parent calls **last**, after
  every other primitive and component. That also puts the list on top, which
  is where an open menu has to be.

      graph
      |> Dropdown.draw_control(filter_opts)
      |> Dropdown.draw_control(sort_opts)
      |> TextField.add_to_graph(...)
      |> Dropdown.draw_overlay(open_opts)   # last

  ## What a parent owns

  Open state and hover are *component-local* — one consumer, no meaning
  outside it, so `AGENTS.md` keeps them out of the stores. The parent holds
  `open_dropdown` and `hover`, opens on a positional press on the control's
  own id, and then **captures input** for the life of the open list:

      :ok = capture_input(scene, [:cursor_pos, :cursor_button])

  Captured events skip hit-testing (context `nil`), so while open the parent
  resolves everything by geometry — `option_at/2` for hover and choice,
  `over_control?/2` for a toggle-shut press — and any other press closes the
  list. Capture is also what stops the rest of the app reacting underneath:
  requested input (the list pane's row hover, most visibly) is suppressed
  while any scene holds a capture, which is exactly the behaviour an open
  menu owes its surroundings. Release on every close path.

  An earlier version used a full-screen transparent scrim for dismissal and
  hover instead. It worked for clicks but not for hover (`:cursor_pos` never
  reached it positionally), and it could not stop the panes' *requested*
  input from hovering the rows beneath the open list.
  """

  import Scenic.Primitives

  alias TodoMe.GUI.Theme

  @row_h 32
  @caret_w 18

  @doc "The height of the closed control, and of one option row."
  def row_height, do: @row_h

  @doc """
  Draws the closed control: exactly three primitives, always.

  Required: `:id`, `:items`, `:selected`, `:at`, `:width`.
  Optional: `:open?` (only changes the border and the caret) and `:focused?`
  (a heavier accent border: the control has the keyboard).
  """
  def draw_control(graph, opts) do
    id = Keyword.fetch!(opts, :id)
    {x, y} = Keyword.fetch!(opts, :at)
    width = Keyword.fetch!(opts, :width)
    open? = Keyword.get(opts, :open?, false)
    focused? = Keyword.get(opts, :focused?, false)
    label = label_for(Keyword.fetch!(opts, :items), Keyword.get(opts, :selected))
    # Room from the text's inset to the caret's leading edge, plus the pixel a
    # glyph's advance spends on its own side bearing: a longer label is
    # shortened with "…" rather than drawn under the ▾ (QA B-101).
    label = shorten(label, width - 8 - @caret_w + 1)

    graph
    |> rect({width, @row_h},
      # The control keeps the caller's own id, unadorned: it is what appears in
      # Scenic's semantic table, so `click_element("filter_select")` — every
      # spex, and scenic_mcp generally — goes on working. Only the parts that
      # need to be told apart get compound ids.
      id: id,
      fill: Theme.color(:surface),
      stroke: border(open?, focused?),
      input: [:cursor_button],
      translate: {x, y}
    )
    |> text(label,
      font: Theme.font_name(),
      font_size: Theme.font_size(:body),
      fill: Theme.color(:text),
      translate: {x + 8, y + @row_h - 10}
    )
    |> caret(x + width - @caret_w, y, open?)
  end

  @doc """
  Draws the open option list. Call this **last**.

  Needs everything `draw_control/2` does, plus optionally `:hover` and
  `:direction` (`:down` | `:up` | `{:at, top}`, see `direction_for/3`), and
  `:list_width` when the list should be wider than a squeezed control.
  Passing `nil` draws nothing, so a parent can call it unconditionally.
  Dismissal and hover are the parent's job via captured input — see the
  moduledoc — so there is no scrim here.
  """
  def draw_overlay(graph, nil), do: graph

  def draw_overlay(graph, opts) do
    id = Keyword.fetch!(opts, :id)
    items = Keyword.fetch!(opts, :items)
    selected = Keyword.get(opts, :selected)
    {x, y} = Keyword.fetch!(opts, :at)
    width = list_width(opts)
    hover = Keyword.get(opts, :hover)
    count = length(items)
    top = list_top(y, count, direction(opts))

    graph
    |> rect({width, count * @row_h},
      fill: Theme.color(:panel),
      stroke: {1, Theme.color(:border)},
      translate: {x, top}
    )
    |> then(fn g ->
      items
      |> Enum.with_index()
      |> Enum.reduce(g, fn {{label, value}, index}, acc ->
        option(acc, id, label, index, x, top + index * @row_h, width, value == selected, hover)
      end)
    end)
  end

  @doc """
  The option index under `coords`, or `nil`.

  The parent owns hover state but not the geometry, so the arithmetic lives
  here beside the drawing it has to agree with.
  """
  def option_at(opts, {cx, cy}) do
    items = Keyword.fetch!(opts, :items)
    {x, y} = Keyword.fetch!(opts, :at)
    width = list_width(opts)
    count = length(items)

    if cx < x or cx > x + width do
      nil
    else
      index = floor((cy - list_top(y, count, direction(opts))) / @row_h)
      if index >= 0 and index < count, do: index, else: nil
    end
  end

  @doc "Whether `coords` sit on the closed control itself — the toggle press."
  def over_control?(opts, {cx, cy}) do
    {x, y} = Keyword.fetch!(opts, :at)
    width = Keyword.fetch!(opts, :width)

    cx >= x and cx <= x + width and cy >= y and cy <= y + @row_h
  end

  @doc "The value at `index`, or `nil`, so a parent never indexes the list itself."
  def value_at(items, index) do
    case Enum.at(items, index) do
      {_label, value} -> value
      nil -> nil
    end
  end

  @doc "The index of the selected value, or `nil`."
  def selected_index(opts) do
    selected = Keyword.get(opts, :selected)
    Enum.find_index(Keyword.fetch!(opts, :items), fn {_label, value} -> value == selected end)
  end

  @doc """
  The option `step` rows on from `hover` — Up and Down in an open list —
  stopping at either end. With nothing highlighted it starts from the
  selected option, so the first Down from "P2" lands on "P3".
  """
  def step(opts, hover, step) do
    last = length(Keyword.fetch!(opts, :items)) - 1

    case hover || selected_index(opts) do
      nil when step > 0 -> 0
      nil -> last
      index -> index |> Kernel.+(step) |> max(0) |> min(last)
    end
  end

  @doc """
  Where an option list of `count` rows would open, given the room below it.

  A list that runs off the bottom of the window is not a list anyone can use,
  and the priority ladder is eleven rows deep.
  """
  def direction_for(y, count, viewport_height) do
    height = count * @row_h

    cond do
      y + @row_h + 1 + height <= viewport_height -> :down
      y - 1 - height >= 0 -> :up
      # Fits neither way (a short window, B-051): pin the list inside the
      # room, over the control, rather than run it off the top.
      true -> {:at, max(viewport_height - height, 0)}
    end
  end

  # ── the pick's double-click (QA B-155) ─────────────────────────────────────

  @double_click_ms 500
  @double_click_px 8

  @doc """
  Holds the pointer for a moment after an option is picked.

  The press that picks closes the list and releases the capture, so the
  second press of a double-click on the option, ~60 ms later, used to land on
  whatever the list had covered: a TODO row under the toolbar's Sort list, the
  Due picker under the details pane's Status list (QA B-155). For
  `#{@double_click_ms}` ms the parent keeps `:cursor_button` alone captured
  and passes every press to `held_press/2`. The keyboard is never held.
  """
  def hold_after_pick(scene, {x, y}) do
    px = @double_click_px
    hold_pointer(scene, {x - px, y - px, x + px, y + px})
  end

  @doc """
  The same hold after a press opened a menu: the tools bar's three dots
  toggle the one menu on every press, so the second press of a double-click
  would close the menu the first had opened (QA B-156, found on the icon
  menus the dots replaced in T-97); the details pane holds its date picker's
  area the same way. `area` is the control that opened it,
  `{left, top, right, bottom}` in the parent's coordinates.
  """
  def hold_after_open(scene, area), do: hold_pointer(scene, area)

  @doc """
  The same hold after a menubar row was picked: the press runs the row and
  closes the menu, and the second press of a double-click landed on whatever
  the menu had covered, opening the TODO row behind "Complete / reopen" (QA
  B-224). `area` is the closed menu, `{left, top, right, bottom}` in the
  parent's coordinates.
  """
  def hold_after_menu_pick(scene, area), do: hold_pointer(scene, area)

  defp hold_pointer(scene, area) do
    :ok = Scenic.Scene.capture_input(scene, [:cursor_button])
    ref = make_ref()
    Process.send_after(self(), {:end_pick_hold, ref}, @double_click_ms)
    Scenic.Scene.assign(scene, pick_hold: {ref, area})
  end

  @doc """
  A press while a pick is held: one at the pick point (and any release) is
  the double-click's tail and goes nowhere; any other ends the hold and goes
  back to the viewport to route as usual, as a toolbar list re-sends a key.
  """
  def held_press(scene, {button, action, mods, {x, y} = coords}) do
    {_ref, {left, top, right, bottom}} = scene.assigns.pick_hold

    if action == 0 or
         (button == :btn_left and x >= left and x <= right and y >= top and y <= bottom) do
      scene
    else
      scene = release_pick_hold(scene)
      global = Scenic.Scene.local_to_global(scene, coords)
      Scenic.ViewPort.Input.send(scene.viewport, {:cursor_button, {button, action, mods, global}})
      scene
    end
  end

  @doc """
  The hold's timer. A list opened meanwhile (from the keyboard) owns the
  capture now, so only the hold is forgotten. A host with no lists (the
  confirms) always releases.
  """
  def end_pick_hold(%{assigns: %{pick_hold: {ref, _}}} = scene, ref) do
    if Map.get(scene.assigns.state, :open_dropdown) == nil,
      do: release_pick_hold(scene),
      else: Scenic.Scene.assign(scene, pick_hold: nil)
  end

  def end_pick_hold(scene, _stale_ref), do: scene

  defp release_pick_hold(scene) do
    :ok = Scenic.Scene.release_input(scene, [:cursor_button])
    Scenic.Scene.assign(scene, pick_hold: nil)
  end

  # ── drawing ────────────────────────────────────────────────────────────────

  defp border(_open?, true), do: {2, Theme.color(:accent)}
  defp border(true, _focused?), do: {1, Theme.color(:accent)}
  defp border(false, _focused?), do: {1, Theme.color(:border)}

  defp caret(graph, x, y, open?) do
    mid = y + @row_h / 2
    {base, point} = if open?, do: {mid + 3, mid - 3}, else: {mid - 3, mid + 3}

    triangle(graph, {{x, base}, {x + 10, base}, {x + 5, point}}, fill: Theme.color(:text_muted))
  end

  defp option(graph, id, label, index, x, y, width, selected?, hover) do
    fill =
      cond do
        hover == index -> Theme.color(:surface_raised)
        selected? -> Theme.color(:surface)
        true -> Theme.color(:panel)
      end

    graph
    |> rect({width, @row_h},
      id: {:dropdown_option, id, index},
      fill: fill,
      input: [:cursor_button],
      translate: {x, y}
    )
    |> text(label,
      font: Theme.font_name(),
      font_size: Theme.font_size(:body),
      fill: Theme.color(if(selected?, do: :text, else: :text_muted)),
      translate: {x + 8, y + @row_h - 10}
    )
  end

  # One pixel clear of the control so their borders do not double up; opening
  # upward puts the list's *last* row against that gap.
  defp list_top(y, _count, :down), do: y + @row_h + 1
  defp list_top(y, count, :up), do: y - 1 - count * @row_h
  defp list_top(_y, _count, {:at, top}), do: top

  defp direction(opts), do: Keyword.get(opts, :direction, :down)

  defp shorten(label, available) when available > 0 do
    size = Theme.font_size(:body)
    %{metrics: metrics} = Theme.font(size)

    # `FontMetrics.shorten/5` keeps room for its "…" even when the label
    # fits: "Priority (low first)" read "Priority (low first…" (QA B-384).
    with true <- FontMetrics.width(label, size, metrics) > available,
         shortened when is_binary(shortened) <-
           FontMetrics.shorten(label, available, size, metrics, terminator: "…") do
      # A cut at a space read "Due …", a gap before the "…" (QA B-256).
      if shortened == label, do: label, else: String.replace(shortened, ~r/\s+…$/u, "…")
    else
      _fits_or_unmeasurable -> label
    end
  end

  defp shorten(label, _available), do: label

  # A control squeezed by a narrow window keeps its list at full width, so
  # every option still reads whole (QA B-043).
  defp list_width(opts), do: Keyword.get(opts, :list_width, Keyword.fetch!(opts, :width))

  defp label_for(items, selected) do
    Enum.find_value(items, "", fn {label, value} -> value == selected && label end)
  end
end
