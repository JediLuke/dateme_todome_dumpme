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
