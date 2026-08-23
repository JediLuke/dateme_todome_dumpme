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

  # Layout constants, mirroring TodoMe.GUI.Theme. Spex cannot read the theme —
  # the boundary keeps `TodoMe.Core` and `TodoMe.GUI` private — and Scenic's
  # semantic table reports a card's own translate rather than where it ended up
  # on screen, so row positions are computed here. If the theme's row height
  # changes, these clicks land on the wrong row and the spex say so loudly,
  # which is the intended failure mode.
  @title_bar_height 56
  @tools_bar_height 52
  @row_height 56
  @row_gap 4
  @checkbox_x 16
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

  @doc "Clicks the row showing `title`, by its position in the visible list."
  def click_todo!(title) do
    {x, y} = row_point(visible_index!(title))
    Probes.click(x, y)
    Process.sleep(@settle_ms)
    :ok
  end

  @doc "Ticks the completion checkbox on the row showing `title`."
  def click_checkbox!(title) do
    {_x, y} = row_point(visible_index!(title))
    Probes.click(@checkbox_x, y)
    Process.sleep(@settle_ms)
    :ok
  end

  @doc """
  Opens `dropdown_id` and clicks the option at `index` (0-based).

  A dropdown's options are drawn by the widget rather than registered as
  clickable elements, so they are located from where the control itself
  actually is. `click_element` reports the screen point it clicked — the only
  reliable source of a component-relative element's absolute position, since
  the semantic table stores each component's own coordinates — and
  `ScenicWidgets.SpareParts.LukesDropDown` opens its list one pixel below the
  control with each row the control's height.
  """
  def choose_option!(dropdown_id, index) when is_integer(index) and index >= 0 do
    {x, y} = click_element_at!(dropdown_id)
    Process.sleep(@settle_ms * 2)

    row_height = 32
    Probes.click(x, y + row_height / 2 + 1 + index * row_height + row_height / 2)
    Process.sleep(@settle_ms * 2)
    :ok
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

  defp visible_index!(title) do
    todos = TodoStore.sync()

    Enum.find_index(todos.visible, &(&1.title == title)) ||
      raise "#{inspect(title)} is not in the visible list; it holds " <>
              inspect(Enum.map(todos.visible, & &1.title))
  end

  @doc "Finds a seeded TODO by title, or fails loudly."
  def todo!(title) do
    Enum.find(TodoStore.sync().all, &(&1.title == title)) ||
      raise "no TODO titled #{inspect(title)} — the fixture is not what this spex expects"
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
