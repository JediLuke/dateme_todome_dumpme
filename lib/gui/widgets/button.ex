defmodule TodoMe.GUI.Widgets.Button do
  @moduledoc """
  A button — the twelve in TodoMe, from "New TODO" to "Keep".

  **Pure `draw/2`, no process**, like `TodoCard` and `Dropdown`, and for the
  reason those two exist plus one that is specific to buttons.

  `Scenic.Components.button` is a component, so it is a child process that
  Scenic starts and stops as its parent's graph changes. Both dialogs draw an
  empty graph when closed, which removes their buttons from the pushed graph,
  which shuts those processes down. Close a dialog while a button is still
  initialising and Scenic logs

      Scene exited or crashed before it was done initializing.
      module: Scenic.Component.Button, reason: :shutdown

  That is an error, so `fail_on_error_logs` fails whichever spex happened to be
  running — an intermittent that failed two of four full suite runs on
  2026-08-30 without ever failing the same spex alone. A primitive has no
  process to shut down, so closing a dialog is a graph that no longer draws
  some rectangles, and nothing races.

  The tools bar's view toggle already worked this way. This generalises it.

  ## What a parent owns

  A click arrives as input on the button's own id, which is also what Scenic's
  semantic table exposes, so `click_element("create_todo")` keeps working:

      def handle_input({:cursor_button, {:btn_left, 1, _, _}}, :create_todo, scene)

  Act on the **press**, per `AGENTS.md`: only the press is delivered to the
  primitive under the cursor, and the release goes to whoever captured input.

  The id and `input:` go on the rectangle, never on the enclosing group —
  `Scenic.Primitive.Group` implements no `contains_point?/2`, so a group is
  never hit-tested and a button built that way silently ignores every click.
  """

  import Scenic.Primitives

  alias TodoMe.GUI.Theme

  @doc """
  Where a key moves a dialog's button ring over `ids` from `focused`, or
  `nil` when the key is no ring move.

  Tab and Right go on, Shift+Tab and Left go back, wrapping, as the ring on
  Merlinex's river prompts (M-339, M-368; Merlinex M-434 / QA F-347: the
  two apps' questions answered different keys in one window). A Left or
  Right with Alt or Ctrl is a chord (Alt+Left is "back"), not a ring move.
  """
  def ring_move(ids, focused, key, mods) do
    case ring_step(key, List.wrap(mods)) do
      nil ->
        nil

      step ->
        n = length(ids)
        at = Enum.find_index(ids, &(&1 == focused)) || 0
        Enum.at(ids, rem(at + step + n, n))
    end
  end

  defp ring_step(:key_tab, mods), do: if(:shift in mods, do: -1, else: 1)

  defp ring_step(arrow, mods) when arrow in [:key_left, :key_right] do
    cond do
      :alt in mods or :ctrl in mods -> nil
      arrow == :key_left -> -1
      true -> 1
    end
  end

  defp ring_step(_other, _mods), do: nil

  @doc """
  Adds a button to `graph`.

  Required: `:id`, `:label`, `:at` (`{x, y}`), `:width`.
  Optional: `:height` (defaults to `Theme.height(:control)`), `:variant`
  (`:default` | `:primary` | `:danger` | `:disabled`, the last drawn muted
  for a button whose press can only say why it does nothing), `:font_size` (defaults to the
  label size; the X close glyph draws larger) and `:label_id` (an id for
  the label, for a host that moves the button in place).
  """
  def draw(graph, opts) do
    id = Keyword.fetch!(opts, :id)
    label = Keyword.fetch!(opts, :label)
    {x, y} = Keyword.fetch!(opts, :at)
    width = Keyword.fetch!(opts, :width)
    height = Keyword.get(opts, :height, Theme.height(:control))
    variant = Keyword.get(opts, :variant, :default)
    font_size = Keyword.get(opts, :font_size, Theme.font_size(:label))

    graph
    |> rrect({width, height, Theme.radius()},
      id: id,
      fill: fill(variant),
      stroke: {1, Theme.color(:border)},
      input: [:cursor_button],
      translate: {x, y}
    )
    |> text(label,
      id: Keyword.get(opts, :label_id),
      font: Theme.font_name(),
      font_size: font_size,
      fill: text_color(variant),
      text_align: :center,
      translate: {x + width / 2, y + height / 2 + font_size * 0.36}
    )
  end

  defp fill(:primary), do: Theme.color(:accent)
  defp fill(:danger), do: Theme.color(:error)
  defp fill(:disabled), do: Theme.color(:surface)
  defp fill(_default), do: Theme.color(:surface_raised)

  # The filled variants carry dark text for the same reason the chips do: at
  # these weights, light-on-accent is the pair that fails to read.
  defp text_color(:primary), do: Theme.color(:text_inverse)
  defp text_color(:danger), do: Theme.color(:text_inverse)
  defp text_color(:disabled), do: Theme.color(:text_faint)
  defp text_color(_default), do: Theme.color(:text)
end
