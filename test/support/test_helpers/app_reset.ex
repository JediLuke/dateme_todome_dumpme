defmodule TodoMe.TestHelpers.AppReset do
  @moduledoc """
  Returns a running TodoMe to a known state between spex.

  Resets go through the stores, never through the UI. A reset that clicks its
  way back to the list cannot be trusted to run before a test of clicking, and
  a spex that starts from an unknown view fails for reasons that have nothing
  to do with what it is testing.
  """

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.MemexSeeder

  @settle_ms 250

  @doc "Dismisses overlays, restores the list view, and re-seeds the memex."
  def reset! do
    dismiss_overlays()
    MemexSeeder.reset!()
    Process.sleep(@settle_ms)
    :ok
  end

  @doc "Restores the view without touching the collection."
  def reset_view! do
    dismiss_overlays()
    MemexSeeder.reset_view()
    Process.sleep(@settle_ms)
    :ok
  end

  @doc """
  Presses Escape twice with a pause.

  A focused text widget consumes the first Escape itself, so one is not always
  enough to get back to the list.
  """
  def dismiss_overlays do
    Probes.send_keys("escape", [])
    Process.sleep(120)
    Probes.send_keys("escape", [])
    Process.sleep(180)
    ViewStore.close_dialog()
    ViewStore.sync()
    :ok
  end

  @doc """
  The TODO titles present in the drawn scripts, in no particular order.

  **Presence only.** `ScenicMcp.Query.text_with_positions/0` does not resolve
  transforms in this app — every title comes back at `{x: 0, y: 0}` — so this
  cannot say what order rows appear in or which are on screen after scrolling.
  Use `row_owner_at/1` for anything positional: a click resolves through
  Scenic's real hit-testing, which is the only geometry oracle that is honest
  here.

  A title is only reported when drawn in full: `TodoCard` ellipsises a title
  too wide for its row.
  """
  def rendered_titles do
    Process.sleep(@settle_ms)
    known = MapSet.new(TodoStore.sync().all, & &1.title)

    ScenicMcp.Query.text_with_positions()
    |> Enum.map(& &1.text)
    |> Enum.filter(&MapSet.member?(known, &1))
    |> Enum.uniq()
  end

  @doc """
  Clicks the given screen point and returns the uuid of the TODO now under the
  cursor, or nil if the click landed on no row.

  This is the spex suite's geometry oracle. Scenic delivers a positional press
  to the primitive actually under the pointer, so if a click at a fixed point
  selects a different TODO after scrolling, the rows really moved — which no
  amount of reading the store can tell you.

  The cursor is cleared first, deliberately. Reading "did the cursor change?"
  cannot tell a miss from a click on the row that was already under the cursor,
  and a cursor left over from an earlier scenario then reads as a hit at the
  first point probed — which is exactly how a working scroll looked broken.
  With the cursor nil beforehand, any uuid afterwards is a real hit.
  """
  def row_owner_at({x, y}) do
    TodoStore.set_cursor(nil)
    ViewStore.close_details()
    TodoStore.sync()
    ViewStore.sync()

    Probes.click(x, y)
    Process.sleep(@settle_ms)

    TodoStore.sync().cursor
  end

  @doc "Scrolls the wheel over a point inside the list pane."
  def scroll_list(clicks, opts \\ []) when is_integer(clicks) do
    x = Keyword.get(opts, :x, 400)
    y = Keyword.get(opts, :y, 500)

    Probes.send_mouse_move(x, y)
    Process.sleep(80)

    step = if clicks < 0, do: -1, else: 1

    Enum.each(1..abs(clicks), fn _ ->
      Probes.send_scroll(0, step, x, y)
      Process.sleep(20)
    end)

    Process.sleep(@settle_ms)
    :ok
  end

  @doc """
  A TODO's priority as an integer, for order assertions.

  Untriaged sorts as 0, matching `TodoMe.Core.Query.int_priority/1` — which the
  boundary keeps private, so the rule is restated here rather than reached for.
  """
  def priority_of(%Memelex.TidBit{meta: meta}) do
    case meta do
      [%{"priority" => p} | _] when is_binary(p) -> String.to_integer(p)
      [%{"priority" => p} | _] when is_integer(p) -> p
      _ -> 0
    end
  end

  @doc "The current TODO snapshot, after letting queued casts drain."
  def todos do
    Process.sleep(@settle_ms)
    TodoStore.sync()
  end

  @doc "The current view snapshot, after letting queued casts drain."
  def view do
    Process.sleep(@settle_ms)
    ViewStore.sync()
  end

  # Layout constants, mirroring TodoMe.GUI.Theme, for `row_point/1` and the
  # sweeps below. Spex cannot read the theme — the boundary keeps
  # `TodoMe.Core` and `TodoMe.GUI` private. `click_todo!/1` and
  # `click_checkbox!/1` no longer use them: they press the row's own shapes
  # through `element_rect!/1` (T-4), which carries the semantic bounds through
  # the scene's transform. A spex still on `row_point/1` breaks when the
  # theme's row height changes; prefer `element_point!/2` or `row_y!/1`.
  @title_bar_height 56
  @tools_bar_height 52
  @row_height 56
  @row_gap 4
  @row_text_x 220

  # The list pane runs from below the tools bar to above the status bar.
  @status_bar_height 26
  @viewport_height 1005

  @doc """
  The TODO occupying the lowest row currently drawn, or nil if none is.

  Probes upward from the bottom of the window rather than computing where the
  last row ought to be. Two things make a computed point wrong: row-grid points
  (`row_point/1`) only line up with real rows while the scroll offset is a
  multiple of the row pitch, which it is not at the bottom of a clamped scroll;
  and the pane's true bottom edge depends on layout constants this module can
  only mirror, not read. Sweeping asks the app where its rows actually are.
  """
  def bottom_row_owner(opts \\ []) do
    from = Keyword.get(opts, :from, @viewport_height - @status_bar_height - 6)
    to = Keyword.get(opts, :to, @title_bar_height + @tools_bar_height)

    from
    |> Stream.iterate(&(&1 - 12))
    |> Stream.take_while(&(&1 > to))
    |> Enum.find_value(fn y ->
      case row_owner_at({@row_text_x, y}) do
        nil -> nil
        uuid -> uuid
      end
    end)
  end

  @doc "The screen point at the centre of visible row `index` (0-based)."
  def row_point(index) when is_integer(index) and index >= 0 do
    y =
      @title_bar_height + @tools_bar_height + index * (@row_height + @row_gap) + @row_height / 2

    {@row_text_x, y}
  end

  @doc """
  Clicks the row showing `title`: its card, found by the card's semantic id
  (`{:todo_card, uuid}`), not by the row's place in the list (T-4).
  """
  def click_todo!(title) do
    press_element!({:todo_card, visible_todo!(title).uuid})
    Process.sleep(@settle_ms)
    :ok
  end

  @doc "Ticks the completion checkbox on the row showing `title`, by its id."
  def click_checkbox!(title) do
    press_element!({:todo_check, visible_todo!(title).uuid})
    Process.sleep(@settle_ms)
    :ok
  end

  @doc """
  The window y of the middle of the row showing `title`, from its card's own
  rectangle (T-4), for a spex that presses or drags at an x of its own (a
  caret, a checkbox, a note, a drag's grip). Unlike `row_point/1` it follows
  the row wherever the layout and the scroll have put it.
  """
  def row_y!(title) do
    {_x, y} = element_point!({:todo_card, visible_todo!(title).uuid})
    y
  end

  @doc """
  The window point at `x` on the row showing `title`, its y from the row's card
  like `row_y!/1`, after the viewport's own hit test has put that row under the
  exact point: its card, checkbox, caret or accent (any `{kind, uuid}` id of
  the row). For a spex that presses at an x of its own, so a row scrolled under
  the tools bar or into the status bar is refused, not pressed blind (T-4).
  """
  def row_point!(title, x) do
    uuid = visible_todo!(title).uuid
    {_x, y} = element_point!({:todo_card, uuid})
    point = {x, y}

    assert_hit_by!(point, "the row #{inspect(title)}", fn
      {_kind, ^uuid} -> true
      _other -> false
    end)

    point
  end

  @doc """
  The titles of the list's rows as drawn, top to bottom, counting only rows a
  press can reach: every list card (`{:todo_card, uuid}` in an attached scene)
  whose middle, at the list's text x, the viewport's own hit test puts on that
  same row (T-4). A row scrolled under the tools bar or into the status bar is
  clipped from view but still registered, so it is left out.

  For a spex that means "the third row on screen" after a scroll: the row comes
  from what is drawn, not from the theme's row height, and `row_point!/2` then
  finds it by its title. With the board shown, its cards are the attached ones.
  """
  def drawn_rows do
    {:ok, viewport} = Scenic.ViewPort.info(:main_viewport)
    todos = TodoStore.sync()

    viewport.semantic_table
    |> :ets.tab2list()
    |> Enum.flat_map(fn
      {{scene, _entry_id}, %{id: {:todo_card, uuid}, screen_bounds: %{}} = entry} ->
        if Map.get(entry, :hidden, false),
          do: [],
          else: [{uuid, window_rect(viewport, scene, entry)}]

      _other ->
        []
    end)
    # The board's cards outlive its scene while the list is shown, and a
    # parked pane's at about -20,000: only attached scenes are drawn.
    |> Enum.flat_map(fn
      {uuid, {:attached, {_scene, {_left, top, _width, height}}}} -> [{uuid, top + height / 2}]
      _detached -> []
    end)
    |> Enum.filter(fn {uuid, y} ->
      match?({:ok, _pid, {_kind, ^uuid}}, Scenic.ViewPort.find_point(viewport, {@row_text_x, y}))
    end)
    |> Enum.sort_by(fn {_uuid, y} -> y end)
    |> Enum.map(fn {uuid, _y} ->
      Enum.find_value(todos.all, &(&1.uuid == uuid && &1.title)) ||
        raise "a drawn row's TODO #{uuid} is not in the store"
    end)
  end

  @doc """
  The title of the row drawn `index`th (0-based) from the top of the list,
  as `drawn_rows/0` counts them.
  """
  def drawn_row!(index) when is_integer(index) and index >= 0 do
    rows = drawn_rows()

    Enum.at(rows, index) ||
      raise "the list draws #{length(rows)} rows a press can reach, not #{index + 1}: " <>
              inspect(rows)
  end

  @doc """
  Waits until the viewport's own hit test puts the row of `uuid` under
  `point`, i.e. until a press there would be routed to that row (T-79), for
  at most `timeout_ms`. Returns `{:ok, ms}`, how long it waited, or
  `{:not_within, timeout_ms}`.

  This is what a spex that presses straight after the list moves waits on,
  instead of a fixed sleep: the press is hit-tested against what is drawn,
  so it lands when the row is there, however busy the machine. Each poll is
  a call into the viewport, which also takes the list's graph pushes, so it
  polls every 5 ms rather than spin.
  """
  def await_row_under(uuid, point, timeout_ms) do
    {:ok, viewport} = Scenic.ViewPort.info(:main_viewport)
    started = System.monotonic_time(:millisecond)
    await_row_under(viewport, uuid, point, started, started + timeout_ms)
  end

  defp await_row_under(viewport, uuid, point, started, deadline) do
    now = System.monotonic_time(:millisecond)

    case Scenic.ViewPort.find_point(viewport, point) do
      {:ok, _pid, {_kind, ^uuid}} ->
        {:ok, now - started}

      _other when now >= deadline ->
        {:not_within, deadline - started}

      _other ->
        Process.sleep(5)
        await_row_under(viewport, uuid, point, started, deadline)
    end
  end

  @doc """
  Presses a drawn element by its semantic id, at a fraction of its size
  (`{0.5, 0.5}` is its centre). Returns the window point pressed.

  For a shape that carries `id:`, wherever the layout has put it (T-4): the
  spex says *what* it presses, and a redesign that moves the thing does not
  break it.
  """
  def press_element!(id, fraction \\ {0.5, 0.5}) do
    {x, y} = element_point!(id, fraction)
    assert_hit!(id, {x, y})
    Probes.click(x, y)
    {x, y}
  end

  # Before pressing, ask the viewport's own hit test what is under the point.
  # The rectangle can lie inside the window and still be covered: a row
  # scrolled half under the tools bar, or below the pane into the status bar,
  # is clipped from view but still registered, and a press there lands on the
  # cover. Fails naming what would take the press instead (T-4 part 2).
  #
  # `find_point/2` hit-tests shapes taking *any* input, while a real press is
  # routed only to shapes taking `:cursor_button`. So a shape that takes only
  # the wheel or the pointer's moves, drawn over a row, makes this refuse a
  # press that would in fact land: a false "covered", never a false pass. None
  # overlaps a row today (the `[:cursor_scroll]` shapes are in `tools_bar.ex`,
  # `calendar_pane.ex` and `todo_details_pane.ex`); if a refusal looks wrong,
  # look there first. Scenic offers no `find_point` by input type.
  defp assert_hit!(id, point), do: assert_hit_by!(point, inspect(id), &(&1 == id))

  defp assert_hit_by!(point, meant_for, hit?, tries \\ 5) do
    {:ok, viewport} = Scenic.ViewPort.info(:main_viewport)
    found = Scenic.ViewPort.find_point(viewport, point)

    case found do
      {:ok, _pid, id} ->
        if hit?.(id), do: :ok, else: retry_hit!(point, meant_for, hit?, tries, found)

      _miss ->
        retry_hit!(point, meant_for, hit?, tries, found)
    end
  end

  defp retry_hit!(point, meant_for, hit?, tries, _found) when tries > 0 do
    Process.sleep(100)
    assert_hit_by!(point, meant_for, hit?, tries - 1)
  end

  defp retry_hit!(point, meant_for, _hit?, _tries, {:ok, _pid, other}) do
    raise "a press at #{inspect(point)} meant for #{meant_for} would land on " <>
            "#{inspect(other)}: the element is covered or clipped there"
  end

  defp retry_hit!(point, meant_for, _hit?, _tries, _not_found) do
    raise "a press at #{inspect(point)} meant for #{meant_for} would land on " <>
            "nothing that takes input"
  end

  @doc """
  The window point at `{fx, fy}` of an element's own size, without pressing.
  Fails if the element is not drawn, is drawn twice, or the point is outside
  the window (a row scrolled out of its pane is a test's mistake, not a miss to
  shrug off).
  """
  def element_point!(id, {fx, fy} \\ {0.5, 0.5}) do
    {left, top, width, height} = element_rect!(id)
    {x, y} = {left + width * fx, top + height * fy}
    {:ok, %Scenic.ViewPort{size: {vw, vh}}} = Scenic.ViewPort.info(:main_viewport)

    if x < 0 or y < 0 or x >= vw or y >= vh do
      raise "#{inspect(id)} is at #{inspect({x, y})}, outside the #{vw}×#{vh} window"
    end

    {x, y}
  end

  @doc """
  An element's rectangle in window coordinates, `{left, top, width, height}`,
  from the semantic table: its own bounds carried through its scene's
  transform. Only primitives with `id:` register; a component's bounds carry no
  size, so this is for shapes.
  """
  def element_rect!(id, tries \\ 10) do
    {:ok, viewport} = Scenic.ViewPort.info(:main_viewport)

    rects =
      viewport.semantic_table
      |> :ets.tab2list()
      |> Enum.filter(fn
        # The table also holds a summary per scene (`elements`, `by_type`).
        {_key, %{id: ^id, screen_bounds: %{}} = entry} -> not Map.get(entry, :hidden, false)
        _other -> false
      end)
      |> Enum.map(fn {{scene, _entry_id}, entry} -> window_rect(viewport, scene, entry) end)
      # A dialog, confirm or pane that is shut is not removed: it is parked
      # off screen (`@parked -20_000` in `confirm_delete.ex`, `confirm_complete.ex`,
      # `todo_details_pane.ex`, `new_todo_dialog.ex`), so its entries stay in
      # the table at about -20,000. Those are not drawn. They go before
      # `drop_detached/1` looks for attached scenes, so a parked entry never
      # counts as the attached one that hides a detached scene's real one.
      |> Enum.reject(fn {_kind, {_scene, {left, top, _w, _h}}} ->
        left <= -10_000 or top <= -10_000
      end)
      |> drop_detached()

    case rects do
      [{_scene, rect}] ->
        rect

      [] when tries > 0 ->
        Process.sleep(100)
        element_rect!(id, tries - 1)

      [] ->
        raise "#{inspect(id)} is not drawn"

      several ->
        raise "#{inspect(id)} is drawn #{length(several)} times, as {scene, rect}: " <>
                inspect(several)
    end
  end

  # What `Scenic.ViewPort.Semantic.click_element/3` does to find its point:
  # the semantic bounds are in the scene's frame. A scene with no transform is
  # the root, or one no longer attached, whose entries outlive it.
  defp window_rect(viewport, scene, %{screen_bounds: b}) do
    case GenServer.call(viewport.pid, {:fetch_scene_tx, scene}) do
      {:ok, tx} ->
        {left, top} = Scenic.Math.Matrix.project_vector(tx, {b.left, b.top})

        {right, bottom} =
          Scenic.Math.Matrix.project_vector(tx, {b.left + b.width, b.top + b.height})

        {:attached, {scene, {left, top, right - left, bottom - top}}}

      {:error, :not_found} ->
        {:untransformed, {scene, {b.left, b.top, b.width, b.height}}}
    end
  end

  # The board's cards stay in the table while the list is shown (same ids,
  # `{:todo_card, uuid}`), under a scene that has no transform any more. When
  # any candidate's scene is attached, only those count. Spex 337 pins this.
  defp drop_detached(candidates) do
    attached = for {:attached, scene_rect} <- candidates, do: scene_rect
    if attached == [], do: Enum.map(candidates, &elem(&1, 1)), else: attached
  end

  # One snapshot: finding the index in one and reading it from a second would
  # give a neighbour's TODO if a write landed between them.
  defp visible_todo!(title) do
    todos = TodoStore.sync()

    Enum.find(todos.visible, &(&1.title == title)) ||
      raise "#{inspect(title)} is not in the visible list; it holds " <>
              inspect(Enum.map(todos.visible, & &1.title))
  end

  @doc """
  Opens `dropdown_id` and clicks the option at `index` (0-based).

  The option's position is computed from where the control actually is —
  `click_element` reports the screen point it clicked, and the dropdown opens
  its list one pixel below the control, each row as tall as the open list's own
  option rects report (read from the semantic table: the boundary keeps
  `TodoMe.GUI` private, QA B-003).

  Clicking the option by its own id would be tidier, and the widget does give
  each one `{:dropdown_option, id, index}`, but `click_element` resolves names
  through a table that holds only atoms, and `find_clickable` reports bounds in
  the *component's* coordinates rather than the screen's. Neither is usable on
  its own, so the arithmetic stays — with the open list waited for rather than
  assumed, which is what actually failed before ("P1 did not save on pass 1 of
  5"): the second click went out while the list was still closed and landed on
  whatever was underneath.
  """
  def choose_option!(dropdown_id, index) when is_integer(index) and index >= 0 do
    {x, y} = open_option_point!(dropdown_id, index)
    Probes.click(x, y)
    Process.sleep(@settle_ms * 2)
    :ok
  end

  @doc """
  Opens `dropdown_id` and returns the window point of its option `index`,
  unpressed: `choose_option!/2`'s arithmetic, for a spex that presses the
  option some other way (twice, QA B-155).
  """
  def open_option_point!(dropdown_id, index) when is_integer(index) and index >= 0 do
    {x, y} = click_element_at!(dropdown_id)
    row_height = await_open!(dropdown_id)

    {x, y + row_height / 2 + 1 + index * row_height + row_height / 2}
  end

  defp to_string_safe(value) when is_binary(value), do: value
  defp to_string_safe(value), do: inspect(value)

  # The list is open once its options are in the semantic table. Returns the
  # first option's height: each option is one row-tall rect, so its bounds give
  # the row height in any coordinate frame.
  defp await_open!(dropdown_id, tries \\ 20) do
    first_option =
      case ScenicMcp.Tools.find_clickable_elements(%{}) do
        {:ok, %{elements: elements}} ->
          # The elements come back sanitised for JSON, so the keys are strings
          # and the id is whatever survived that — match the tuple or its
          # printed form rather than assuming which.
          wanted = {:dropdown_option, dropdown_id, 0}
          printed = inspect(wanted)

          Enum.find(elements, fn element ->
            id = Map.get(element, "raw_id") || Map.get(element, :raw_id)
            id == wanted or to_string_safe(id) == printed
          end)

        _other ->
          nil
      end

    cond do
      first_option -> option_height(first_option)
      tries > 0 -> Process.sleep(50) && await_open!(dropdown_id, tries - 1)
      true -> raise "#{inspect(dropdown_id)} never opened its option list"
    end
  end

  defp option_height(element) do
    bounds = Map.get(element, "bounds") || Map.get(element, :bounds)
    Map.get(bounds, "height") || Map.get(bounds, :height)
  end

  @doc "Clicks an element by id and returns the screen point that was clicked."
  def click_element_at!(id) do
    case ScenicMcp.Tools.click_element(%{"element_id" => to_string(id)}) do
      {:ok, %{clicked_at: %{x: x, y: y}}} ->
        {x, y}

      other ->
        raise "could not click #{inspect(id)}: #{inspect(other)}"
    end
  end

  @doc """
  The on-screen origin of a registered element, waiting out semantic lag.

  Right after a dialog or pane unparks, the semantic table can still hold the
  parked origin at -20k; clicks computed from that go nowhere. Polls until
  the element registers at positive coordinates.
  """
  def element_origin!(id, tries \\ 10) do
    {x, y} = registered_origin(id)

    cond do
      is_number(x) and x > 0 and y > 0 ->
        {x, y}

      tries > 0 ->
        Process.sleep(200)
        element_origin!(id, tries - 1)

      true ->
        raise "#{inspect(id)} never registered on-screen (last #{inspect({x, y})})"
    end
  end

  @doc "Like `focus_field!/3` but clicking a known screen point directly."
  def focus_point!({x, y}, tries \\ 3) do
    Probes.click(x, y)
    Process.sleep(400)

    if field_focused?(x, y) do
      :ok
    else
      if tries > 0 do
        focus_point!({x, y}, tries - 1)
      else
        raise "no field took focus at #{inspect({x, y})} after several clicks"
      end
    end
  end

  @doc """
  Clicks into a TextField until its focus border confirms focus took.

  A click landing while the surrounding layout is still settling can be
  judged against a stale transform; a person absorbs that by clicking again.
  `{dx, dy}` is the offset from the field's origin to click at.
  """
  def focus_field!(id, {dx, dy} \\ {0, 0}, tries \\ 3) do
    # `click_element` resolves a component's real screen point — semantic
    # bounds are parent-local for some parents and useless for arithmetic.
    {x, y} = click_element_at!(id)
    if {dx, dy} != {0, 0}, do: Probes.click(x + dx, y + dy)
    Process.sleep(400)

    if field_focused?(x + dx, y + dy) do
      :ok
    else
      if tries > 0 do
        focus_field!(id, {dx, dy}, tries - 1)
      else
        raise "#{inspect(id)} would not take focus after several clicks"
      end
    end
  end

  # The focused border {100, 160, 220} somewhere in a box around the click —
  # the border encloses the field, so any hit means focus took.
  defp field_focused?(x, y) do
    {:ok, path} = TodoMe.TestHelpers.Screenshot.take!("/tmp/todome_focus_probe.png", 175)

    {width, height, channels, pixels} = TodoMe.TestHelpers.Png.decode!(path)

    xs = max(trunc(x) - 90, 0)..min(trunc(x) + 90, width - 1)//2
    ys = max(trunc(y) - 20, 0)..min(trunc(y) + 20, height - 1)//2

    # The border draws BLENDED — (67, 98, 133) where the token says
    # {100, 160, 220} — so exact matching misses it. "Blue well clear of the
    # unfocused border" is the honest predicate: unfocused {66, 69, 84} has
    # b - r = 18; the focused blend has 66+, and the caret is the full token.
    Enum.any?(ys, fn py ->
      Enum.any?(xs, fn px ->
        offset = (py * width + px) * channels
        <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
        b - r >= 45 and b >= 110 and g > r
      end)
    end)
  end

  @doc "Finds a seeded TODO by title, or fails loudly."
  def todo!(title) do
    Enum.find(TodoStore.sync().all, &(&1.title == title)) ||
      raise "no TODO titled #{inspect(title)} — the fixture is not what this spex expects"
  end

  @doc """
  Waits for `text` to appear on screen, and says so.

  The store is synchronous — `wait_for_todos/2` returns once the commit has
  landed — but the screen is *eventually* consistent with it: the panes are
  separate processes that receive the snapshot, rebuild and `push_graph`, and
  only then does the text reach the script table `Query.text_visible?/1` reads.

  Asserting on the store and then on the screen in the same breath is
  therefore a race, and it is one that hides: it fails a few times in a
  hundred, on whichever spex happened to run, and passes the moment anything
  slows the loop down — including adding a log line to find it.
  """
  def wait_for_text?(text, timeout_ms \\ 3_000) do
    poll(fn -> ScenicMcp.Query.text_visible?(text) end, timeout_ms)
  end

  @doc "Waits for `text` to *stop* being on screen."
  def wait_for_no_text?(text, timeout_ms \\ 3_000) do
    poll(fn -> not ScenicMcp.Query.text_visible?(text) end, timeout_ms)
  end

  @doc """
  Waits for one drawn string to match `regex`.

  `wait_for_text?/2` is a substring match on all drawn text, so a word the
  list or a parked dialog also draws ("Untriaged") proves nothing about the
  board (QA B-173). Match the whole string only the wanted view draws.
  """
  def wait_for_text_matching?(regex, timeout_ms \\ 3_000) do
    poll(fn -> Enum.any?(ScenicMcp.Query.rendered_text_list(), &(&1 =~ regex)) end, timeout_ms)
  end

  @doc """
  Waits for `text` to be drawn as a whole string exactly `count` times.

  A dialog naming a TODO draws its title where the list row already does,
  so only the second copy is the dialog's (QA B-367).
  """
  def wait_for_text_count?(text, count, timeout_ms \\ 3_000) do
    poll(
      fn -> Enum.count(ScenicMcp.Query.rendered_text_list(), &(&1 == text)) == count end,
      timeout_ms
    )
  end

  @doc """
  Waits for a row of clickable primitives to be registered on screen, left to
  right, on one line.

  A closed modal is parked at -20k, not emptied (QA B-170), so its labels
  stay in `ScenicMcp.Query.rendered_text_list/0`: `wait_for_text?/2` finds
  "Just this one" with every dialog shut. Name the buttons that draw the
  labels instead. Start the row with one the dialog always draws: a dropped
  primitive's semantic entry is never removed, so ConfirmDelete's
  `:confirm_delete_one` stays "on screen" after it closes, and only its order
  against the always-current `:confirm_delete_no` shows the row is drawn now.
  """
  def wait_for_on_screen?(ids, timeout_ms \\ 3_000) do
    poll(
      fn ->
        origins = Enum.map(ids, &registered_origin/1)
        xs = Enum.map(origins, &elem(&1, 0))

        Enum.all?(origins, fn {x, y} -> is_number(x) and x > 0 and y > 0 end) and
          xs == Enum.uniq(Enum.sort(xs)) and
          length(Enum.uniq(Enum.map(origins, &elem(&1, 1)))) == 1
      end,
      timeout_ms
    )
  end

  defp registered_origin(id) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        (Map.get(e, "raw_id") || Map.get(e, :raw_id)) in [id, to_string(id)]
      end)

    bounds = element && (Map.get(element, "bounds") || Map.get(element, :bounds))
    x = bounds && (Map.get(bounds, "left") || Map.get(bounds, :left))
    y = bounds && (Map.get(bounds, "top") || Map.get(bounds, :top))
    {x, y}
  end

  @doc """
  `wait_for_no_text?/2`, not counting the details pane's History timeline.

  Since QA B-048 every edit is logged there ("Status: Done → Untriaged"), so a
  spex asserting that an old value has gone from the cards and chips must not
  count the timeline line that records its going.
  """
  def wait_for_no_text_outside_history?(text, timeout_ms \\ 3_000) do
    poll(
      fn ->
        ScenicMcp.Query.rendered_text_list()
        |> Enum.reject(&(&1 =~ ~r/^\d{4}-\d\d-\d\d(?: \d\d:\d\d)?  \S/))
        |> Enum.all?(&(not String.contains?(&1, text)))
      end,
      timeout_ms
    )
  end

  defp poll(fun, timeout_ms) do
    deadline = System.monotonic_time(:millisecond) + timeout_ms
    do_poll(fun, deadline)
  end

  defp do_poll(fun, deadline) do
    cond do
      fun.() -> true
      System.monotonic_time(:millisecond) >= deadline -> false
      true -> Process.sleep(50) && do_poll(fun, deadline)
    end
  end

  @doc "Waits for a condition on the TODO snapshot."
  def wait_for_todos(fun, timeout_ms \\ 3_000),
    do: wait(fn -> fun.(TodoStore.sync()) end, timeout_ms)

  @doc "Waits for a condition on the view snapshot."
  def wait_for_view(fun, timeout_ms \\ 3_000),
    do: wait(fn -> fun.(ViewStore.sync()) end, timeout_ms)

  defp wait(fun, timeout_ms) do
    deadline = System.monotonic_time(:millisecond) + timeout_ms
    do_wait(fun, deadline)
  end

  defp do_wait(fun, deadline) do
    case fun.() do
      falsy when falsy in [nil, false] ->
        if System.monotonic_time(:millisecond) >= deadline do
          false
        else
          Process.sleep(50)
          do_wait(fun, deadline)
        end

      value ->
        value
    end
  end
end
