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
  * `:shortcut` — the human rendering of the keys
  * `:keys` — `{key, modifiers}` patterns **as the driver actually delivers
    them**. That is not always the obvious atom: `scenic_driver_local` maps
    X11's Escape to `:key_esc`, so a binding on `:key_escape` matches nothing
    a real keyboard produces. The names here come from
    `scenic_driver_local/lib/from_port.ex`.
  * `:scope` — which focus/mode this applies in; `:global` means always

  What a command *does* is `actions/2`, matched on `:id`. The table stays
  pure data (a module attribute cannot hold anonymous functions, and pure data
  is what the help overlay and the tests want anyway), and every command's
  behaviour sits in one readable block below it.

  `actions/2` returning `[]` is a no-op, which is how bindings that need a
  cursor behave when there is nothing to point at.
  """

  alias TodoMe.RadixCache.{TodoStore, ViewStore}

  @commands [
    # ── navigation ──────────────────────────────────────────────────────────
    %{
      id: :cursor_down,
      label: "Next TODO",
      shortcut: "j / down",
      description: "Move the cursor down.",
      keys: [{:key_j, []}, {:key_down, []}],
      scope: [:list, :kanban]
    },
    %{
      id: :cursor_up,
      label: "Previous TODO",
      shortcut: "k / up",
      description: "Move the cursor up.",
      keys: [{:key_k, []}, {:key_up, []}],
      scope: [:list, :kanban]
    },
    %{
      id: :cursor_column_left,
      label: "Column left",
      shortcut: "h / left",
      description: "Move the cursor to the previous board column.",
      keys: [{:key_h, []}, {:key_left, []}],
      scope: [:kanban]
    },
    %{
      id: :cursor_column_right,
      label: "Column right",
      shortcut: "l / right",
      description: "Move the cursor to the next board column.",
      keys: [{:key_l, []}, {:key_right, []}],
      scope: [:kanban]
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
      scope: [:list, :kanban]
    },
    %{
      id: :cursor_page_up,
      label: "Page up",
      shortcut: "pgup",
      description: "Move the cursor up one screenful.",
      keys: [{:key_pageup, []}],
      scope: [:list, :kanban]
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
      scope: [:list, :kanban]
    },
    %{
      id: :search,
      label: "Search",
      shortcut: "/",
      description: "Search titles and descriptions.",
      keys: [{:key_slash, []}],
      scope: [:list, :kanban]
    },
    %{
      id: :toggle_view,
      label: "List / Kanban",
      shortcut: "tab",
      description: "Switch between the list and the board.",
      keys: [{:key_tab, []}],
      scope: [:list, :kanban]
    },
    %{
      id: :help,
      label: "Keyboard shortcuts",
      shortcut: "?",
      description: "Show this list.",
      keys: [{:key_slash, [:shift]}],
      scope: [:global]
    },
    %{
      id: :escape,
      label: "Back",
      shortcut: "esc",
      description: "Close the overlay, the editor, or the details pane.",
      keys: [{:key_esc, []}],
      scope: [:global]
    }
  ]

  @doc "Every command, in help order."
  def all, do: @commands

  def fetch!(id) do
    Enum.find(@commands, &(&1.id == id)) ||
      raise ArgumentError, "unknown command #{inspect(id)}"
  end

  @doc "Aligned `shortcut  label` lines for the help overlay."
  def shortcut_lines do
    width = @commands |> Enum.map(&String.length(&1.shortcut)) |> Enum.max()

    Enum.map(@commands, fn command ->
      String.pad_trailing(command.shortcut, width + 3) <> command.label
    end)
  end

  # ── what each command does ────────────────────────────────────────────────

  @doc """
  The actions a command performs in this context.

  An action is `{module, function, args}` — a call the root scene makes on a
  store. Nothing here touches Scenic, so the whole keyboard layer is testable
  as data.
  """
  def actions(id, context)

  def actions(:cursor_down, ctx), do: move(ctx, :down)
  def actions(:cursor_up, ctx), do: move(ctx, :up)
  def actions(:cursor_column_left, ctx), do: move(ctx, :left)
  def actions(:cursor_column_right, ctx), do: move(ctx, :right)
  def actions(:cursor_first, ctx), do: move(ctx, :first)
  def actions(:cursor_last, ctx), do: move(ctx, :last)
  def actions(:cursor_page_down, ctx), do: page(ctx, :down)
  def actions(:cursor_page_up, ctx), do: page(ctx, :up)

  def actions(:open_details, ctx),
    do: with_cursor(ctx, fn uuid -> [{ViewStore, :open_details, [uuid]}] end)

  def actions(:toggle_complete, ctx),
    do: with_cursor(ctx, fn uuid -> [{TodoStore, :toggle_complete, [uuid]}] end)

  def actions(:status_left, _ctx), do: [{TodoStore, :move_cursor_status, [-1]}]
  def actions(:status_right, _ctx), do: [{TodoStore, :move_cursor_status, [1]}]

  # Delete asks first, and it asks about whatever is open; if nothing is open,
  # the cursor's TODO is opened so the question names a specific record.
  def actions(:delete_todo, %{selected_uuid: uuid} = _ctx) when is_binary(uuid),
    do: [{ViewStore, :open_dialog, [:confirm_delete]}]

  def actions(:delete_todo, ctx) do
    with_cursor(ctx, fn uuid ->
      [{ViewStore, :open_details, [uuid]}, {ViewStore, :open_dialog, [:confirm_delete]}]
    end)
  end

  # Editing needs something open. Pressing `e` on a cursor that is not open
  # yet does the obvious thing rather than nothing.
  def actions(:edit_todo, %{selected_uuid: uuid}) when is_binary(uuid),
    do: [{ViewStore, :set_editing, [true]}]

  def actions(:edit_todo, ctx) do
    with_cursor(ctx, fn uuid ->
      [{ViewStore, :open_details, [uuid]}, {ViewStore, :set_editing, [true]}]
    end)
  end

  def actions(:new_todo, _ctx), do: [{ViewStore, :open_dialog, [:new_todo]}]
  def actions(:search, _ctx), do: [{ViewStore, :set_focus, [:search]}]
  def actions(:toggle_view, _ctx), do: [{ViewStore, :toggle_mode, []}]
  def actions(:help, _ctx), do: [{ViewStore, :open_dialog, [:help]}]

  # Escape unwinds one layer at a time, in the order a user expects to get out
  # of things.
  def actions(:escape, %{dialog: dialog}) when not is_nil(dialog),
    do: [{ViewStore, :close_dialog, []}]

  def actions(:escape, %{editing?: true}), do: [{ViewStore, :set_editing, [false]}]
  def actions(:escape, %{focus: :search}), do: [{ViewStore, :set_focus, [:list]}]

  def actions(:escape, %{selected_uuid: uuid}) when is_binary(uuid),
    do: [{ViewStore, :close_details, []}]

  def actions(:escape, _ctx), do: []

  defp move(context, direction), do: [{TodoStore, :move_cursor, [direction, context.mode]}]

  defp page(context, direction),
    do: [{TodoStore, :move_cursor, [{:page, direction, context.page_rows}, context.mode]}]

  defp with_cursor(%{cursor: nil}, _fun), do: []
  defp with_cursor(%{cursor: uuid}, fun), do: fun.(uuid)
end
