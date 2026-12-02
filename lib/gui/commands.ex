defmodule TodoMe.GUI.Commands do
  @moduledoc """
  Every user command in one table: its label, its keys, where it applies, and
  what it does.

  quillex keeps the same table (`Quillex.Commands`) for menu labels and the
  shortcut help, but dispatches keys with one `handle_input` clause per
  shortcut in its root scene. TodoMe goes one step further and dispatches
  *from* the table, so a binding cannot exist without help text and help text
  cannot drift from the binding — the help overlay and the keymap read the
  same list. If that holds up here it is worth feeding back to quillex.

  ## Fields

  * `:id` — stable atom, used in tests and help
  * `:label`, `:description` — what the help overlay shows
  * `:shortcut` — the human rendering of the keys; `nil` for a menu-only
    command
  * `:keys` — `{key, modifiers}` patterns **as the driver actually delivers
    them**, or `[]` for a command reached only from the menubar (Help: the
    user ruled that `?` must never open it, QA B-011). That is not always the obvious atom: `scenic_driver_local` maps
    X11's Escape to `:key_esc`, so a binding on `:key_escape` matches nothing
    a real keyboard produces. The names here come from
    `scenic_driver_local/lib/from_port.ex`.
  * `:scope` — which focus/mode this applies in; `:global` means always
    unless a text field is taking text, when only `:typing` commands apply
  * `:repeat` — `true` if holding the key repeats the command. Only cursor
    movement does: a held space or Enter must act once, not flip completion
    at the repeat rate or leak out of a dialog it just closed (QA B-017)

  What a command *does* is `actions/2`, matched on `:id`. The table stays
  pure data (a module attribute cannot hold anonymous functions, and pure data
  is what the help overlay and the tests want anyway), and every command's
  behaviour sits in one readable block below it.

  `actions/2` returning `[]` is a no-op, which is how bindings that need a
  cursor behave when there is nothing to point at.
  """

  alias TodoMe.Core.{Blockers, Cursor, Subtasks}
  alias TodoMe.RadixCache.{TodoStore, ViewStore}

  @commands [
    # ── navigation ──────────────────────────────────────────────────────────
    %{
      id: :cursor_down,
      label: "Next TODO",
      shortcut: "j / down",
      description: "Move the cursor down.",
      keys: [{:key_j, []}, {:key_down, []}],
      scope: [:list, :kanban],
      repeat: true
    },
    %{
      id: :cursor_up,
      label: "Previous TODO",
      shortcut: "k / up",
      description: "Move the cursor up.",
      keys: [{:key_k, []}, {:key_up, []}],
      scope: [:list, :kanban],
      repeat: true
    },
    %{
      id: :cursor_column_left,
      label: "Column left (board)",
      shortcut: "h / left",
      description: "Move the cursor to the previous board column.",
      keys: [{:key_h, []}, {:key_left, []}],
      scope: [:kanban],
      repeat: true
    },
    %{
      id: :cursor_column_right,
      label: "Column right (board)",
      shortcut: "l / right",
      description: "Move the cursor to the next board column.",
      keys: [{:key_l, []}, {:key_right, []}],
      scope: [:kanban],
      repeat: true
    },
    # The tree's keys (QA B-165 piece 4), after the board's: the board keeps
    # the keyboard's `:list` focus, so first match must give it h and l. Not
    # repeating: a held key opens or shuts once, and climbs one parent.
    %{
      id: :collapse_row,
      label: "Hide subtasks, or go to the parent (list)",
      shortcut: "h / left",
      description: "Shut the parent under the cursor, or move up to a subtask's parent.",
      keys: [{:key_h, []}, {:key_left, []}],
      scope: [:list]
    },
    %{
      id: :expand_row,
      label: "Show subtasks (list)",
      shortcut: "l / right",
      description: "Open the parent under the cursor to show its subtasks.",
      keys: [{:key_l, []}, {:key_right, []}],
      scope: [:list]
    },
    %{
      id: :cursor_first,
      label: "First TODO",
      shortcut: "home",
      description: "Jump to the top.",
      keys: [{:key_home, []}],
      scope: [:list, :kanban]
    },
    %{
      id: :cursor_last,
      label: "Last TODO",
      shortcut: "end",
      description: "Jump to the bottom.",
      keys: [{:key_end, []}],
      scope: [:list, :kanban]
    },
    %{
      id: :cursor_page_down,
      label: "Page down",
      shortcut: "pgdn",
      description: "Move the cursor down one screenful.",
      keys: [{:key_pagedown, []}],
      scope: [:list, :kanban],
      repeat: true
    },
    %{
      id: :cursor_page_up,
      label: "Page up",
      shortcut: "pgup",
      description: "Move the cursor up one screenful.",
      keys: [{:key_pageup, []}],
      scope: [:list, :kanban],
      repeat: true
    },

    # ── acting on the cursor ────────────────────────────────────────────────
    %{
      id: :open_details,
      label: "Open TODO",
      shortcut: "enter",
      description: "Open the TODO under the cursor in the details pane.",
      keys: [{:key_enter, []}, {:key_kpenter, []}],
      scope: [:list, :kanban]
    },
    %{
      id: :toggle_complete,
      label: "Complete / reopen",
      shortcut: "space",
      description: "Mark the TODO under the cursor done, or undo that.",
      keys: [{:key_space, []}],
      scope: [:list, :kanban]
    },
    %{
      id: :status_left,
      label: "Move back a column",
      shortcut: "<",
      description: "Move the TODO under the cursor to the previous status.",
      keys: [{:key_comma, [:shift]}],
      scope: [:list, :kanban]
    },
    %{
      id: :status_right,
      label: "Move on a column",
      shortcut: ">",
      description: "Move the TODO under the cursor to the next status.",
      keys: [{:key_dot, [:shift]}],
      scope: [:list, :kanban]
    },
    %{
      id: :delete_todo,
      label: "Delete TODO",
      shortcut: "x / delete",
      description: "Delete the TODO under the cursor, after confirming.",
      keys: [{:key_x, []}, {:key_delete, []}],
      scope: [:list, :kanban, :details]
    },
    %{
      id: :edit_todo,
      label: "Edit TODO",
      shortcut: "e",
      description: "Edit the open TODO's title and description.",
      keys: [{:key_e, []}],
      scope: [:list, :kanban, :details]
    },

    # ── views and overlays ──────────────────────────────────────────────────
    %{
      id: :new_todo,
      label: "New TODO",
      shortcut: "n",
      description: "Create a TODO.",
      keys: [{:key_n, []}],
      scope: [:list, :kanban, :calendar]
    },
    %{
      id: :search,
      label: "Search",
      shortcut: "/ / ctrl+f",
      description: "Search titles and descriptions.",
      # Ctrl+F is the search key in Merlinex, which hosts this list: there
      # it ran nothing, so the query typed after it ran the list's keys
      # (`x` + Enter deleted a TODO, a space completed one; Merlinex M-394).
      keys: [{:key_slash, []}, {:key_f, [:ctrl]}],
      scope: [:list, :kanban, :calendar]
    },
    %{
      id: :toggle_view,
      label: "List / Kanban",
      shortcut: "tab",
      description: "Switch between the list and the board.",
      keys: [{:key_tab, []}],
      scope: [:list, :kanban, :calendar]
    },
    %{
      id: :toggle_calendar,
      label: "Calendar",
      shortcut: "c",
      description: "See the month; esc or c returns to the list.",
      keys: [{:key_c, []}],
      scope: [:list, :kanban, :calendar]
    },
    %{
      id: :help,
      label: "Keyboard shortcuts",
      shortcut: nil,
      description: "List every keyboard shortcut.",
      keys: [],
      scope: [:global]
    },
    %{
      id: :escape,
      label: "Back, or clear the search",
      shortcut: "esc",
      description: "Close the overlay, the editor or the details pane, or clear the search.",
      keys: [{:key_esc, []}],
      scope: [:global, :typing]
    }
  ]

  @doc "Every command, in help order."
  def all, do: @commands

  def fetch!(id) do
    Enum.find(@commands, &(&1.id == id)) ||
      raise ArgumentError, "unknown command #{inspect(id)}"
  end

  @doc "Aligned `shortcut  label` lines for the help overlay: keyed commands only."
  def shortcut_lines do
    keyed = Enum.filter(@commands, &(&1.keys != []))
    width = keyed |> Enum.map(&String.length(&1.shortcut)) |> Enum.max()

    Enum.map(keyed, fn command ->
      String.pad_trailing(command.shortcut, width + 3) <> command.label
    end)
  end

  # ── what each command does ────────────────────────────────────────────────

  @doc """
  Whether the view draws no list, though the keyboard's focus is on it.

  The calendar keeps focus `:list` behind it, so the list's commands would
  act on a cursor it doesn't show: `space` completed a TODO out of sight (QA
  B-296), and so did the TODO menu's "Complete / reopen" (QA F-009). The
  keymap reads this for its scope; `actions/2` answers `[]` for the cursor
  commands in the same state, which is what greys them in the TODO menu. A
  TODO open in the calendar's pane is acted on from the pane (its focus is
  `:details`, so `e` and `x` act there, as do its buttons). The TODO menu's
  rows and their keys act on that open TODO instead (`acts_on_open?/2`).
  """
  defguard list_hidden?(ctx)
           when is_map_key(ctx, :mode) and is_map_key(ctx, :focus) and
                  :erlang.map_get(:mode, ctx) == :calendar and
                  :erlang.map_get(:focus, ctx) == :list

  # The TODO menu's rows: Open, Edit, Complete / reopen and Delete….
  @menu_commands [:open_details, :edit_todo, :toggle_complete, :delete_todo]

  @doc """
  Whether `id` acts on the TODO open in the details pane, not on the list's
  cursor: in the calendar, which draws no list, the TODO menu's rows and
  their keys (enter, e, space, x) act on the TODO the pane shows, so the
  keys the menu prints stay true (Q-109 b, shell spec §2, T-94). With
  nothing open they do nothing (QA F-009).
  """
  def acts_on_open?(id, ctx),
    do:
      id in @menu_commands and Map.get(ctx, :mode) == :calendar and
        is_binary(Map.get(ctx, :selected_uuid))

  @doc """
  The actions a command performs in this context.

  An action is `{module, function, args}` — a call the root scene makes on a
  store. Nothing here touches Scenic, so the whole keyboard layer is testable
  as data.
  """
  def actions(id, context)

  # The commands that act on the list's cursor. The TODO menu runs them by
  # mouse as well as by key, so their guard is here, where both routes meet,
  # and not only in the keymap's scope (QA F-009).
  @cursor_commands [:open_details, :toggle_complete, :status_left, :status_right] ++
                     [:delete_todo, :edit_todo]

  # In the calendar they act on the TODO open in the pane, whatever has the
  # keyboard; with none open, and for the board's status moves, nothing.
  def actions(id, %{mode: :calendar} = ctx) when id in @cursor_commands do
    if acts_on_open?(id, ctx), do: on_open(id, ctx, ctx.selected_uuid), else: []
  end

  def actions(:cursor_down, ctx), do: move(ctx, :down)
  def actions(:cursor_up, ctx), do: move(ctx, :up)
  def actions(:cursor_column_left, ctx), do: move(ctx, :left)
  def actions(:cursor_column_right, ctx), do: move(ctx, :right)
  def actions(:cursor_first, ctx), do: move(ctx, :first)
  def actions(:cursor_last, ctx), do: move(ctx, :last)
  def actions(:cursor_page_down, ctx), do: page(ctx, :down)
  def actions(:cursor_page_up, ctx), do: page(ctx, :up)

  # → opens a shut parent; ← shuts an open one, or climbs from a subtask to
  # the parent drawn above it, as in a file tree (QA B-165 piece 4). During a
  # search a parent held open by a match also opens, showing the misses, as
  # a press on its caret does (QA B-299).
  def actions(:expand_row, ctx) do
    case cursor_row(ctx) do
      {%{uuid: uuid, caret: :collapsed}, _at} ->
        [{TodoStore, :set_expanded, [uuid, true]}]

      {%{uuid: uuid, caret: :expanded}, _at} ->
        if held_open?(ctx, uuid), do: [{TodoStore, :set_expanded, [uuid, true]}], else: []

      _other ->
        []
    end
  end

  def actions(:collapse_row, ctx) do
    case cursor_row(ctx) do
      {%{uuid: uuid, caret: :expanded} = row, at} ->
        if held_open?(ctx, uuid),
          do: climb(ctx, row, at),
          else: [{TodoStore, :set_expanded, [uuid, false]}]

      {%{depth: depth} = row, at} when depth > 0 ->
        climb(ctx, row, at)

      nil ->
        climb_from_hidden(ctx)

      _other ->
        []
    end
  end

  def actions(:open_details, ctx),
    do: with_cursor(ctx, fn uuid -> [{ViewStore, :open_details, [uuid]}] end)

  # The cursor stays on an open TODO another client deleted (QA B-422):
  # completing it would write Done onto the deleted record.
  def actions(:toggle_complete, ctx) do
    with_cursor(ctx, fn uuid ->
      if still_here?(ctx, uuid), do: complete(Map.get(ctx, :all, []), uuid), else: []
    end)
  end

  def actions(:status_left, ctx), do: move_status(ctx, -1)
  def actions(:status_right, ctx), do: move_status(ctx, 1)

  # Delete asks first, and it asks about whatever is open; if nothing is open,
  # about the cursor's TODO, which stays closed, so Keep leaves the view as it
  # was (QA B-092). An open TODO another client deleted leaves nothing to ask
  # about: the pane already says it is gone (QA B-398).
  def actions(:delete_todo, %{selected_uuid: uuid} = ctx) when is_binary(uuid),
    do: on_open(:delete_todo, ctx, uuid)

  def actions(:delete_todo, ctx),
    do: with_cursor(ctx, fn uuid -> [{ViewStore, :confirm_delete, [uuid]}] end)

  # Editing needs something open. Pressing `e` on a cursor that is not open
  # yet does the obvious thing rather than nothing. An open TODO that is gone
  # has no editor to draw: editing it only swallowed every shortcut as typing
  # until Esc (QA B-399).
  def actions(:edit_todo, %{selected_uuid: uuid} = ctx) when is_binary(uuid),
    do: on_open(:edit_todo, ctx, uuid)

  def actions(:edit_todo, ctx) do
    with_cursor(ctx, fn uuid ->
      [{ViewStore, :open_details, [uuid]}, {ViewStore, :set_editing, [true]}]
    end)
  end

  def actions(:new_todo, _ctx), do: [{ViewStore, :open_dialog, [:new_todo]}]
  def actions(:search, _ctx), do: [{ViewStore, :set_focus, [:search]}]
  def actions(:toggle_view, _ctx), do: [{ViewStore, :toggle_mode, []}]
  def actions(:toggle_calendar, _ctx), do: [{ViewStore, :toggle_calendar, []}]
  def actions(:help, _ctx), do: [{ViewStore, :open_dialog, [:help]}]

  # Escape unwinds one layer at a time, in the order a user expects to get out
  # of things. The New TODO dialog unwinds its own layers (an open list, the
  # similar titles beside it, then itself), so the root leaves its Esc alone
  # (QA B-067).
  def actions(:escape, %{dialog: :new_todo}), do: []

  def actions(:escape, %{dialog: dialog}) when not is_nil(dialog),
    do: [{ViewStore, :close_dialog, []}]

  # So does the details editor: its first Esc closes the labels under the
  # Tags field, if they are showing, and only the next cancels (QA B-139).
  def actions(:escape, %{editing?: true}), do: []
  def actions(:escape, %{focus: :search}), do: [{ViewStore, :set_focus, [:list]}]
  def actions(:escape, %{focus: :subtask}), do: [{ViewStore, :set_focus, [:list]}]
  def actions(:escape, %{focus: :parent_pick}), do: [{ViewStore, :set_focus, [:list]}]
  def actions(:escape, %{focus: :blocker_pick}), do: [{ViewStore, :set_focus, [:list]}]

  def actions(:escape, %{selected_uuid: uuid}) when is_binary(uuid),
    do: [{ViewStore, :close_details, []}]

  # Last, on the list: an active search. Esc from the bar only returns to the
  # list, so j/k over the results still works; the next Esc clears it (QA
  # B-058, Q-016). The board and the calendar follow the search too
  # (Merlinex M-397), but Luke's answer cleared it with Esc "on the list" and
  # T-143 kept Esc unchanged there: on them the second Esc keeps the search.
  def actions(:escape, %{mode: :list, search: search}) when is_binary(search) and search != "",
    do: [{TodoStore, :set_search, [""]}]

  def actions(:escape, _ctx), do: []

  # A menu command on the TODO open in the pane. One the pane shows as gone
  # (another client deleted it) leaves nothing to act on (QA B-398, B-399).
  defp on_open(:open_details, _ctx, uuid), do: [{ViewStore, :open_details, [uuid]}]

  defp on_open(id, ctx, uuid) do
    cond do
      not still_here?(ctx, uuid) -> []
      id == :toggle_complete -> complete(Map.get(ctx, :all, []), uuid)
      id == :delete_todo -> [{ViewStore, :open_dialog, [:confirm_delete]}]
      id == :edit_todo -> [{ViewStore, :set_editing, [true]}]
    end
  end

  defp move(context, direction), do: follow(context, direction)

  defp page(context, direction), do: follow(context, {:page, direction, context.page_rows})

  # With the pane open, the pane follows the cursor: a move opens the TODO it
  # lands on, so the highlight and the pane never part and space, Enter, `x`
  # and `e` act on the one TODO both show (QA Q-033). The landing is worked
  # out here and set, not stepped again in the store, so a snapshot a key
  # repeat outran can slow the cursor but never split it from the pane.
  # While the pane holds unsaved text the open is refused with the status
  # line, and the cursor stays where it is.
  defp follow(%{selected_uuid: open} = context, direction) when is_binary(open) do
    case landing(context, direction) do
      nil -> [{TodoStore, :move_cursor, [direction, context.mode]}]
      uuid -> land(context, uuid)
    end
  end

  defp follow(context, direction), do: [{TodoStore, :move_cursor, [direction, context.mode]}]

  # Puts the cursor on `uuid`, opening it when the pane is open.
  defp land(%{selected_uuid: open}, open), do: [{TodoStore, :set_cursor, [open]}]

  defp land(%{selected_uuid: open} = context, uuid) when is_binary(open) do
    if Map.get(context, :pane_unsaved?, false),
      do: [{ViewStore, :open_details, [uuid]}],
      else: [{TodoStore, :set_cursor, [uuid]}, {ViewStore, :open_details, [uuid]}]
  end

  defp land(_context, uuid), do: [{TodoStore, :set_cursor, [uuid]}]

  # The cursor's row in the drawn tree and its index; a "↻" leaf repeats a
  # TODO drawn above it, so it is never the cursor's row.
  defp cursor_row(%{cursor: uuid, mode: :list} = ctx) when is_binary(uuid) do
    ctx
    |> Map.get(:rows, [])
    |> Enum.with_index()
    |> Enum.find(fn {row, _at} -> row.uuid == uuid and not Map.get(row, :loop?, false) end)
  end

  defp cursor_row(_ctx), do: nil

  # An open subtask a shut caret hides has no drawn row, but it sits under
  # the shut one, so ← climbs onto that row, as `k` does (QA B-265).
  defp climb_from_hidden(%{mode: :list} = ctx) do
    case Cursor.hidden_under(ctx.cursor, Map.get(ctx, :rows, []), Map.get(ctx, :all, [])) do
      up when is_binary(up) -> land(ctx, up)
      nil -> []
    end
  end

  defp climb_from_hidden(_ctx), do: []

  # While searching, a row drawn open because a match sits below it can't
  # shut: only a caret pressed open in this search can (Q-036). ← climbs past
  # it, as from a leaf; it did nothing there (QA B-290).
  defp held_open?(ctx, uuid) do
    Map.get(ctx, :search, "") != "" and
      not MapSet.member?(Map.get(ctx, :search_open, MapSet.new()), uuid)
  end

  defp climb(ctx, %{depth: depth}, at) when depth > 0 do
    ctx.rows
    |> Enum.take(at)
    |> Enum.reverse()
    |> Enum.find(&(&1.depth == depth - 1))
    |> case do
      %{uuid: parent} -> land(ctx, parent)
      nil -> []
    end
  end

  defp climb(_ctx, _row, _at), do: []

  defp landing(%{mode: :kanban} = context, direction),
    do: Cursor.move_board(context.cursor, Map.get(context, :board, []), direction)

  # An open TODO a caret shut hides steps from under its parent (QA B-264);
  # one a write re-sorted steps from its old place (T-161).
  defp landing(context, direction) do
    under =
      Cursor.hidden_under(context.cursor, Map.get(context, :rows, []), Map.get(context, :all, []))

    visible = Map.get(context, :visible, [])

    Cursor.moved_step(context.cursor, visible, direction, Map.get(context, :moved_from)) ||
      Cursor.move(context.cursor, visible, direction, under)
  end

  @doc """
  What completing `uuid` does, for every route that completes a TODO: the
  list's space and checkbox, the board's checkbox (both through `tick/3`), the details pane's Complete
  and its subtask rows, and the TODO menu.

  A TODO that is not done yet and still has open subtasks, at any depth,
  asks first (INBOX U-008 item 6, QA B-076 piece 3b), and so does one still
  waiting on an open blocker (INBOX U-011, QA B-275 piece 6); anything else
  toggles as before, so reopening never asks.
  """
  def complete(all, uuid) when is_binary(uuid) do
    if finishes_open_work?(all, uuid),
      do: [{ViewStore, :confirm_complete, [uuid]}],
      else: [{TodoStore, :toggle_complete, [uuid]}]
  end

  @doc """
  What a press on a TODO's checkbox does, in the list and on the board: it
  completes the TODO as `complete/2` does, and, with no TODO open in the
  pane, first moves the cursor onto it, as a click on the row would (but
  opens nothing). The cursor stayed where it was, often on a row scrolled
  out of sight, so the next `space` completed a TODO the user couldn't see
  (QA F-001, T-52). With a TODO open the cursor is that TODO (Q-027), and
  the tick leaves it there. The ticked row is under the pointer, so the
  move scrolls nothing (QA B-164).
  """
  def tick(all, view, uuid) when is_binary(uuid) do
    cursor =
      if is_nil(Map.get(view, :selected_uuid)), do: [{TodoStore, :set_cursor, [uuid]}], else: []

    cursor ++ complete(all, uuid)
  end

  @doc """
  What choosing `status` for `uuid` does, for the routes that set a status
  rather than complete: the details pane's Status dropdown and a card dropped
  on a board column. Done on a TODO with open subtasks or open blockers
  asks, as completing does (QA Q-023, B-275); its Cancel leaves the old
  status.
  """
  def set_status(all, uuid, status) when is_binary(uuid) do
    if status == "done" and finishes_open_work?(all, uuid),
      do: [{ViewStore, :confirm_complete, [uuid]}],
      else: [{TodoStore, :set_status, [uuid, status]}]
  end

  # `<` and `>`: the store knows the columns, so only a step into Done that
  # would finish open work is decided here (QA Q-023). A cursor left on an
  # open TODO another client deleted has no status to step (QA B-422), nor
  # one the list doesn't draw with the pane shut (QA B-425).
  defp move_status(ctx, steps) do
    with uuid when is_binary(uuid) <- Map.get(ctx, :cursor),
         true <- (still_here?(ctx, uuid) and not unseen?(ctx)) || :gone,
         :done <- Cursor.adjacent_column(uuid, Map.get(ctx, :board, []), steps),
         true <- finishes_open_work?(Map.get(ctx, :all, []), uuid) do
      [{ViewStore, :confirm_complete, [uuid]}]
    else
      :gone -> []
      _no_question -> [{TodoStore, :move_cursor_status, [steps]}]
    end
  end

  # Open subtasks below it, or an open TODO it still waits on (QA B-275).
  defp finishes_open_work?(all, uuid) do
    todo = Enum.find(all, &(&1.uuid == uuid))

    todo != nil and todo.status != "done" and
      (Subtasks.open_descendants(all, uuid) != [] or Blockers.waiting?(all, todo))
  end

  @doc "Runs a list of actions, as the root scene runs a key's."
  def run(actions),
    do: Enum.each(actions, fn {module, function, args} -> apply(module, function, args) end)

  defp with_cursor(%{cursor: nil}, _fun), do: []
  defp with_cursor(%{cursor: uuid} = ctx, fun), do: if(unseen?(ctx), do: [], else: fun.(uuid))

  @doc """
  Whether the list's cursor is on a TODO it doesn't draw, with the pane shut.

  A search that hid the open TODO keeps the cursor on it (Q-027); once the
  pane is closed nothing shows it, so space, Enter, `x`, `e` and `<>` would
  act on a TODO you can't see (QA B-425). `j`/`k` still step onto the rows.
  The board draws what the list's search hides, so it is never unseen there.
  """
  def unseen?(%{mode: :list, selected_uuid: nil, cursor: uuid} = ctx) when is_binary(uuid) do
    case Map.fetch(ctx, :visible) do
      {:ok, visible} -> not Enum.any?(visible, &(&1.uuid == uuid))
      :error -> false
    end
  end

  def unseen?(_ctx), do: false

  # Whether the open TODO is still in the snapshot (`Keymap.context/3` always
  # sets `all`), or another client has deleted it under the pane.
  defp still_here?(ctx, uuid), do: Enum.any?(Map.get(ctx, :all, []), &(&1.uuid == uuid))
end
