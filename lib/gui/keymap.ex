defmodule TodoMe.GUI.Keymap do
  @moduledoc """
  Turns raw Scenic key input into store actions.

  This is the whole of the frontend keymap, and it is pure: given a key and a
  context it returns a list of actions and touches nothing. That is what keeps
  the store line honest — the backend receives `move_cursor(:down, :list)` and
  has no idea whether that came from `j`, the down arrow, a menu item or a
  test.

  Matching is over `TodoMe.GUI.Commands`, first match wins, and scope decides
  applicability: a command applies when its scope includes `:global`, the
  current focus, or (when the list or board has the keyboard) the current view
  mode. Unmatched keys return `[]`, because a TODO app should not swallow keys
  it has no use for.

  Only key *presses* are translated. Scenic reports press, repeat and release
  as 1, 2 and 0; acting on release as well would run every command twice.
  """

  alias TodoMe.GUI.Commands

  @press 1
  @repeat 2

  @doc """
  The matching context, derived from both retained snapshots.

  The cursor comes from the TODO snapshot and the focus from the view
  snapshot, which is why the root scene subscribes to both: a keymap that
  could not see the cursor would have to ask a store synchronously on every
  keystroke.

  `page_rows` is how far Page Up/Down moves. It is a fixed, sane number rather
  than the pane's real row count because the keymap must stay pure — the pane
  clamps anything that overshoots, so the worst case is landing at the end.
  """
  def context(view, todos, page_rows \\ 10) do
    %{
      mode: Map.get(view, :mode, :list),
      focus: Map.get(view, :focus, :list),
      cursor: Map.get(todos, :cursor),
      selected_uuid: Map.get(view, :selected_uuid),
      editing?: Map.get(view, :editing?, false),
      dialog: Map.get(view, :dialog),
      page_rows: page_rows
    }
  end

  @doc """
  Actions for a key event, or `[]`.

  Accepts Scenic's `{key, value, modifiers}` tuple.
  """
  def translate({key, value, modifiers}, context) when value in [@press, @repeat] do
    case find_command(key, modifiers, context) do
      nil -> []
      command -> Commands.actions(command.id, context)
    end
  end

  def translate(_input, _context), do: []

  @doc "The command a key would run in this context, or `nil`."
  def find_command(key, modifiers, context) do
    Enum.find(Commands.all(), fn command ->
      in_scope?(command, context) and matches_keys?(command, key, modifiers)
    end)
  end

  defp matches_keys?(%{keys: keys}, key, modifiers) do
    Enum.any?(keys, fn {expected_key, expected_mods} ->
      expected_key == key and same_modifiers?(expected_mods, modifiers)
    end)
  end

  # Modifiers are compared as sets: Scenic reports them in whatever order the
  # driver saw them, and `[:ctrl, :shift]` must match `[:shift, :ctrl]`.
  defp same_modifiers?(expected, actual) do
    MapSet.new(expected) == MapSet.new(List.wrap(actual))
  end

  defp in_scope?(%{scope: scope}, context) do
    cond do
      :global in scope -> true
      # While a dialog is up or a text field has the keyboard, only global
      # commands (Escape, help) apply — everything else belongs to the widget
      # that has focus.
      context.dialog != nil -> false
      context.focus == :search -> false
      context.focus in scope -> true
      context.focus in [:list, :details] and context.mode in scope -> true
      true -> false
    end
  end
end
