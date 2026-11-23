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
  it has no use for. While a text field is taking text, only Escape applies:
  every printable key, `?` included, belongs to the field.

  Only key *presses* are translated. Scenic reports press, repeat and release
  as 1, 2 and 0; acting on release as well would run every command twice.
  """

  alias TodoMe.GUI.Commands
  require Commands

  @press 1
  @repeat 2

  # While the details pane holds unsaved text, the keys that act on a TODO do
  # nothing (QA Q-033, the user's "the keyboard shortcuts should do
  # nothing"). Only the keys: the TODO menu runs the same commands by mouse,
  # and a delete or complete asked for there still asks (QA B-098).
  @held_while_unsaved [:toggle_complete, :status_left, :status_right, :delete_todo, :edit_todo]

  @doc """
  The matching context, derived from both retained snapshots.

  The cursor comes from the TODO snapshot and the focus from the view
  snapshot, which is why the root scene subscribes to both: a keymap that
  could not see the cursor would have to ask a store synchronously on every
  keystroke.

  `page_rows` is how far Page Up/Down moves. The keymap stays pure, so the
  caller passes it: the root scene gives the list pane's whole-row count (QA
  B-395), and anything else gets a fixed ten, which the pane clamps.
  """
  def context(view, todos, page_rows \\ 10) do
    %{
      mode: Map.get(view, :mode, :list),
      focus: Map.get(view, :focus, :list),
      cursor: Map.get(todos, :cursor),
      selected_uuid: Map.get(view, :selected_uuid),
      editing?: Map.get(view, :editing?, false),
      dialog: Map.get(view, :dialog),
      search: Map.get(todos, :search, ""),
      # Completing asks first when the TODO has open subtasks (QA B-076).
      all: Map.get(todos, :all, []),
      # With the pane open, a cursor move opens where it lands, so the
      # keymap works out where that is (QA Q-033).
      visible: Map.get(todos, :visible, []),
      # After a write re-sorted the open TODO, `j`/`k` go on from its old
      # place (list spec §4, T-161).
      moved_from: Map.get(todos, :moved_from),
      # The drawn tree, for → and ← (QA B-165 piece 4).
      rows: Map.get(todos, :rows, []),
      # While searching, the carets pressed open in it, the only ones ←
      # can shut (QA B-290).
      search_open: Map.get(todos, :search_open, MapSet.new()),
      board: Map.get(todos, :board, []),
      pane_unsaved?: Map.get(view, :pane_unsaved?, false),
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
      %{id: id} when id in @held_while_unsaved and context.pane_unsaved? -> []
      %{repeat: true} = command -> Commands.actions(command.id, context)
      command when value == @press -> Commands.actions(command.id, context)
      _held -> []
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
  # Lock states are not chords: a driver that reports Caps or Num Lock must
  # not switch every shortcut off (QA B-016).
  @lock_modifiers [:caps_lock, :num_lock]

  defp same_modifiers?(expected, actual) do
    MapSet.new(expected) == MapSet.new(List.wrap(actual) -- @lock_modifiers)
  end

  defp in_scope?(%{id: id, scope: scope}, context) do
    cond do
      # The root sees every key a text field sees, and a real keyboard sends
      # `?` as a key press as well as a codepoint. While a field is taking
      # text, only commands marked `:typing` (Escape) may act — not even
      # global ones, or `?` in a title opens Help over the draft (QA B-002).
      typing?(context) -> :typing in scope
      :global in scope -> true
      # While a dialog is up only global commands (Escape) apply —
      # everything else belongs to the widget that has focus.
      context.dialog != nil -> false
      # The calendar draws no list, but the keyboard's focus stays `:list`
      # behind it: the list's keys acted on its hidden cursor, so `space`
      # completed a TODO the calendar doesn't show (QA B-296). Only commands
      # that name the calendar apply there; the TODO menu meets the same rule
      # inside `Commands.actions/2` (QA F-009). The TODO menu's keys act
      # there on the TODO open in the pane, as its rows do (Q-109 b, T-94).
      Commands.acts_on_open?(id, context) -> true
      Commands.list_hidden?(context) -> :calendar in scope
      context.focus in scope -> true
      context.focus in [:list, :details] and context.mode in scope -> true
      true -> false
    end
  end

  # The search bar, the pane's three fields (New subtask…, make subtask of…,
  # blocked by…), the details editor and the New TODO dialog are where text
  # is typed.
  defp typing?(context) do
    context.focus in [:search, :subtask, :parent_pick, :blocker_pick] or context.editing? or
      context.dialog == :new_todo
  end
end
