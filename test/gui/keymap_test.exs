defmodule TodoMe.GUI.KeymapTest do
  @moduledoc """
  The keyboard layer is pure, so it is tested as data: a key plus a context
  produces a list of store calls, and nothing is rendered or started.
  """
  use ExUnit.Case, async: true

  alias TodoMe.GUI.{Commands, Keymap}
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestSupport.TidBitFactory

  defp ctx(overrides \\ %{}) do
    base = %{
      mode: :list,
      focus: :list,
      cursor: "todo-1",
      selected_uuid: nil,
      editing?: false,
      dialog: nil,
      search: "",
      page_rows: 10,
      # `Keymap.context/3` always sets it; space and `<`/`>` ask it whether
      # the cursor's TODO still exists (QA B-422).
      all: [TidBitFactory.build(%{uuid: "todo-1"})]
    }

    Map.merge(base, overrides)
  end

  defp press(key, mods \\ []), do: {key, 1, mods}

  defp subtask(parent, title, status) do
    TidBitFactory.build(%{
      title: title,
      status: status,
      links: [%{uuid: parent.uuid, kind: "subtask_of"}],
      meta: [%{}]
    })
  end

  describe "movement" do
    test "j and the down arrow both move the cursor down in list mode" do
      expected = [{TodoStore, :move_cursor, [:down, :list]}]
      assert Keymap.translate(press(:key_j), ctx()) == expected
      assert Keymap.translate(press(:key_down), ctx()) == expected
    end

    test "movement carries the current mode, so the store need not read the view" do
      assert Keymap.translate(press(:key_k), ctx(%{mode: :kanban})) ==
               [{TodoStore, :move_cursor, [:up, :kanban]}]
    end

    test "h and l change column on the board and do nothing on a list row without subtasks" do
      assert Keymap.translate(press(:key_l), ctx(%{mode: :kanban})) ==
               [{TodoStore, :move_cursor, [:right, :kanban]}]

      assert Keymap.translate(press(:key_l), ctx()) == []
    end

    test "paging uses the context's row count" do
      assert Keymap.translate(press(:key_pagedown), ctx(%{page_rows: 7})) ==
               [{TodoStore, :move_cursor, [{:page, :down, 7}, :list]}]
    end

    test "home and end jump to the ends" do
      assert Keymap.translate(press(:key_home), ctx()) ==
               [{TodoStore, :move_cursor, [:first, :list]}]

      assert Keymap.translate(press(:key_end), ctx()) ==
               [{TodoStore, :move_cursor, [:last, :list]}]
    end
  end

  # QA B-165 piece 4: → opens a parent, ← shuts it or climbs to the parent.
  describe "the tree's keys" do
    defp row(uuid, depth, caret \\ :none, loop? \\ false),
      do: %{uuid: uuid, depth: depth, caret: caret, loop?: loop?}

    defp tree(caret) do
      [row("top", 0), row("parent", 0, caret), row("child", 1, :expanded), row("leaf", 2)]
    end

    test "right and l open a shut parent; on an open one or a leaf they do nothing" do
      opened = [{TodoStore, :set_expanded, ["parent", true]}]
      shut = ctx(%{cursor: "parent", rows: tree(:collapsed)})
      assert Keymap.translate(press(:key_right), shut) == opened
      assert Keymap.translate(press(:key_l), shut) == opened

      assert Keymap.translate(press(:key_right), ctx(%{cursor: "parent", rows: tree(:expanded)})) ==
               []

      assert Keymap.translate(press(:key_right), ctx(%{cursor: "leaf", rows: tree(:expanded)})) ==
               []
    end

    test "left and h shut an open parent, and from a subtask climb to the parent above it" do
      open = ctx(%{cursor: "parent", rows: tree(:expanded)})
      shut = [{TodoStore, :set_expanded, ["parent", false]}]
      assert Keymap.translate(press(:key_left), open) == shut
      assert Keymap.translate(press(:key_h), open) == shut

      # An open child shuts first; a leaf climbs one level, not to the top.
      assert Keymap.translate(press(:key_left), %{open | cursor: "child"}) ==
               [{TodoStore, :set_expanded, ["child", false]}]

      assert Keymap.translate(press(:key_left), %{open | cursor: "leaf"}) ==
               [{TodoStore, :set_cursor, ["child"]}]

      # A shut top-level row has nowhere to go.
      assert Keymap.translate(press(:key_left), ctx(%{cursor: "top", rows: tree(:expanded)})) ==
               []
    end

    test "with the pane open, climbing opens the parent, unless the pane holds unsaved text" do
      open = ctx(%{cursor: "leaf", selected_uuid: "leaf", rows: tree(:expanded)})

      assert Keymap.translate(press(:key_left), open) ==
               [{TodoStore, :set_cursor, ["child"]}, {ViewStore, :open_details, ["child"]}]

      # The store refuses the open with its status line; the cursor stays.
      assert Keymap.translate(press(:key_left), Map.put(open, :pane_unsaved?, true)) ==
               [{ViewStore, :open_details, ["child"]}]
    end

    # QA B-290: while searching, a parent drawn open because a match sits
    # below it can't shut (Q-036), so ← climbed nowhere.
    test "during a search, left climbs past a parent the search holds open" do
      searching =
        ctx(%{cursor: "child", rows: tree(:expanded), search: "zebra", search_open: MapSet.new()})

      assert Keymap.translate(press(:key_left), searching) ==
               [{TodoStore, :set_cursor, ["parent"]}]

      # A caret pressed open in this search still shuts first.
      pressed = %{searching | search_open: MapSet.new(["child"])}

      assert Keymap.translate(press(:key_left), pressed) ==
               [{TodoStore, :set_expanded, ["child", false]}]

      # A top-level one has nowhere to go, and is left open.
      assert Keymap.translate(press(:key_left), %{searching | cursor: "parent"}) == []
    end

    # QA B-299: a press on the caret of a parent the search holds open shows
    # its misses; → did nothing there.
    test "during a search, right opens a parent the search holds open, as its caret does" do
      searching =
        ctx(%{cursor: "child", rows: tree(:expanded), search: "zebra", search_open: MapSet.new()})

      assert Keymap.translate(press(:key_right), searching) ==
               [{TodoStore, :set_expanded, ["child", true]}]

      # Once pressed open in this search there is nothing more to open.
      pressed = %{searching | search_open: MapSet.new(["child"])}
      assert Keymap.translate(press(:key_right), pressed) == []
    end

    test "a subtask a shut caret hides climbs onto the shut row, as k does (QA B-265)" do
      parent = TidBitFactory.build(%{uuid: "parent"})
      hidden = subtask(parent, "hidden child", nil)
      all = [TidBitFactory.build(%{uuid: "top"}), parent, hidden]

      shut =
        ctx(%{cursor: hidden.uuid, rows: [row("top", 0), row("parent", 0, :collapsed)], all: all})

      assert Keymap.translate(press(:key_left), shut) == [{TodoStore, :set_cursor, ["parent"]}]
      assert Keymap.translate(press(:key_h), shut) == [{TodoStore, :set_cursor, ["parent"]}]

      assert Keymap.translate(press(:key_left), %{shut | selected_uuid: hidden.uuid}) ==
               [{TodoStore, :set_cursor, ["parent"]}, {ViewStore, :open_details, ["parent"]}]

      # A TODO a query hides has no shut row over it, so nowhere to climb.
      assert Keymap.translate(press(:key_left), %{shut | rows: [row("top", 0)]}) == []
    end

    test "a ↻ leaf repeating the cursor's TODO is not its row" do
      rows = [row("parent", 0, :expanded), row("child", 1), row("parent", 2, :none, true)]

      assert Keymap.translate(press(:key_left), ctx(%{cursor: "parent", rows: rows})) ==
               [{TodoStore, :set_expanded, ["parent", false]}]
    end

    test "a held key acts once; the board keeps h and l, and the calendar ignores them" do
      rows = tree(:collapsed)
      assert Keymap.translate({:key_right, 2, []}, ctx(%{cursor: "parent", rows: rows})) == []

      # The board and the calendar keep the keyboard's `:list` focus.
      assert Keymap.translate(
               press(:key_right),
               ctx(%{mode: :calendar, cursor: "parent", rows: rows})
             ) ==
               []

      assert Keymap.translate(press(:key_l), ctx(%{mode: :kanban, cursor: "parent", rows: rows})) ==
               [{TodoStore, :move_cursor, [:right, :kanban]}]
    end
  end

  # QA Q-033: with the pane open, the pane follows the cursor.
  describe "moving with the pane open" do
    defp rows(uuids), do: Enum.map(uuids, &TidBitFactory.build(%{uuid: &1}))

    defp open_pane(overrides \\ %{}) do
      ctx(
        Map.merge(
          %{cursor: "todo-1", selected_uuid: "todo-1", visible: rows(~w(todo-1 todo-2 todo-3))},
          overrides
        )
      )
    end

    test "j opens the TODO the cursor lands on, and sets the cursor there" do
      assert Keymap.translate(press(:key_j), open_pane()) == [
               {TodoStore, :set_cursor, ["todo-2"]},
               {ViewStore, :open_details, ["todo-2"]}
             ]

      assert Keymap.translate(press(:key_end), open_pane()) == [
               {TodoStore, :set_cursor, ["todo-3"]},
               {ViewStore, :open_details, ["todo-3"]}
             ]
    end

    test "after a re-sort of the open TODO, j and k step from its old place (T-161)" do
      # todo-2 sat between todo-1 and todo-3; a write sorted it to the foot.
      context =
        open_pane(%{
          cursor: "todo-2",
          selected_uuid: "todo-2",
          visible: rows(~w(todo-1 todo-3 todo-4 todo-2)),
          moved_from: {"todo-2", "todo-1", "todo-3"}
        })

      assert Keymap.translate(press(:key_j), context) == [
               {TodoStore, :set_cursor, ["todo-3"]},
               {ViewStore, :open_details, ["todo-3"]}
             ]

      assert Keymap.translate(press(:key_k), context) == [
               {TodoStore, :set_cursor, ["todo-1"]},
               {ViewStore, :open_details, ["todo-1"]}
             ]

      # Without the record, j steps from the new place: the foot.
      assert Keymap.translate(press(:key_j), %{context | moved_from: nil}) ==
               [{TodoStore, :set_cursor, ["todo-2"]}]
    end

    test "a move that lands on the open TODO only sets the cursor" do
      assert Keymap.translate(press(:key_k), open_pane()) ==
               [{TodoStore, :set_cursor, ["todo-1"]}]
    end

    test "a cursor parted from the pane opens where it lands" do
      context = open_pane(%{cursor: "todo-2", selected_uuid: "todo-3"})

      assert Keymap.translate(press(:key_k), context) == [
               {TodoStore, :set_cursor, ["todo-1"]},
               {ViewStore, :open_details, ["todo-1"]}
             ]
    end

    test "the board follows too" do
      board = [{"todo", "Todo", rows(~w(todo-1 todo-2))}, {"done", "Done", rows(~w(todo-9))}]
      context = open_pane(%{mode: :kanban, board: board})

      assert Keymap.translate(press(:key_l), context) == [
               {TodoStore, :set_cursor, ["todo-9"]},
               {ViewStore, :open_details, ["todo-9"]}
             ]
    end

    test "with unsaved text in the pane a move only asks, and the store refuses it" do
      assert Keymap.translate(press(:key_j), open_pane(%{pane_unsaved?: true})) ==
               [{ViewStore, :open_details, ["todo-2"]}]
    end

    test "with unsaved text in the pane the keys that act on a TODO do nothing" do
      for key <- [press(:key_space), press(:key_x), press(:key_e), press(:key_dot, [:shift])] do
        assert Keymap.translate(key, open_pane(%{pane_unsaved?: true})) == [], inspect(key)
      end
    end

    test "with unsaved text in the pane the TODO menu's commands still act" do
      # The menu runs `Commands.actions/2` by mouse (QA B-098, spex 68).
      assert Commands.actions(
               :delete_todo,
               open_pane(%{pane_unsaved?: true, all: [%{uuid: "todo-1"}]})
             ) ==
               [{ViewStore, :open_dialog, [:confirm_delete]}]
    end
  end

  describe "acting on the cursor" do
    test "enter opens the cursor's TODO" do
      assert Keymap.translate(press(:key_enter), ctx()) ==
               [{ViewStore, :open_details, ["todo-1"]}]
    end

    test "space toggles completion" do
      assert Keymap.translate(press(:key_space), ctx()) ==
               [{TodoStore, :toggle_complete, ["todo-1"]}]
    end

    # QA B-425: a search hid the open TODO, then the pane was shut.
    test "with the pane shut, a cursor the list doesn't draw is acted on by nothing" do
      unseen = ctx(%{visible: rows(~w(todo-2 todo-3))})

      for key <- [
            press(:key_space),
            press(:key_enter),
            press(:key_x),
            press(:key_e),
            press(:key_dot, [:shift]),
            press(:key_comma, [:shift])
          ] do
        assert Keymap.translate(key, unseen) == [], inspect(key)
      end

      assert Keymap.translate(press(:key_j), unseen) == [
               {TodoStore, :move_cursor, [:down, :list]}
             ]

      # Open, the pane shows it, so the keys act on it (Q-027).
      assert Keymap.translate(press(:key_space), %{unseen | selected_uuid: "todo-1"}) ==
               [{TodoStore, :toggle_complete, ["todo-1"]}]

      # The board draws what the list's search hides.
      assert Keymap.translate(press(:key_space), %{unseen | mode: :kanban}) ==
               [{TodoStore, :toggle_complete, ["todo-1"]}]
    end

    # INBOX U-008 item 6 (QA B-076 piece 3b): one decision for every route.
    test "space on a TODO with open subtasks asks instead of completing" do
      parent = TidBitFactory.build(%{title: "parent"})
      open = subtask(parent, "open child", nil)
      context = ctx(%{cursor: parent.uuid, all: [parent, open]})

      assert Keymap.translate(press(:key_space), context) ==
               [{ViewStore, :confirm_complete, [parent.uuid]}]
    end

    # QA F-001 (T-52): the tick left the cursor on a row out of sight, and
    # the next space completed that one.
    test "a checkbox tick with the pane shut takes the cursor to the ticked TODO" do
      todo = TidBitFactory.build(%{title: "ticked"})

      assert Commands.tick([todo], %{selected_uuid: nil}, todo.uuid) ==
               [{TodoStore, :set_cursor, [todo.uuid]}, {TodoStore, :toggle_complete, [todo.uuid]}]

      # A view snapshot that hasn't arrived yet is a shut pane.
      assert Commands.tick([todo], %{}, todo.uuid) ==
               [{TodoStore, :set_cursor, [todo.uuid]}, {TodoStore, :toggle_complete, [todo.uuid]}]
    end

    test "a checkbox tick with a TODO open leaves the cursor on the open TODO" do
      todo = TidBitFactory.build(%{title: "ticked"})

      assert Commands.tick([todo], %{selected_uuid: "todo-1"}, todo.uuid) ==
               [{TodoStore, :toggle_complete, [todo.uuid]}]
    end

    test "a tick that asks first still takes the cursor to the TODO it asks about" do
      parent = TidBitFactory.build(%{title: "parent"})
      open = subtask(parent, "open child", nil)

      assert Commands.tick([parent, open], %{selected_uuid: nil}, parent.uuid) ==
               [
                 {TodoStore, :set_cursor, [parent.uuid]},
                 {ViewStore, :confirm_complete, [parent.uuid]}
               ]
    end

    test "with every subtask done or cancelled, or when reopening, nothing asks" do
      parent = TidBitFactory.build(%{title: "parent"})
      finished = [subtask(parent, "a", "done"), subtask(parent, "b", "cancelled")]

      assert Commands.complete([parent | finished], parent.uuid) ==
               [{TodoStore, :toggle_complete, [parent.uuid]}]

      done = %{parent | status: "done"}
      open = subtask(parent, "open child", nil)

      assert Commands.complete([done, open], parent.uuid) ==
               [{TodoStore, :toggle_complete, [parent.uuid]}]
    end

    # The cursor stays on an open TODO another client deleted (QA B-422):
    # completing or stepping it would write onto the deleted record.
    test "space, < and > on a cursor whose TODO is gone do nothing" do
      gone = ctx(%{cursor: "todo-9", selected_uuid: "todo-9"})
      assert Keymap.translate(press(:key_space), gone) == []
      assert Keymap.translate(press(:key_comma, [:shift]), gone) == []
      assert Keymap.translate(press(:key_dot, [:shift]), gone) == []
    end

    test "commands needing a cursor do nothing when there is none" do
      empty = ctx(%{cursor: nil})
      assert Keymap.translate(press(:key_enter), empty) == []
      assert Keymap.translate(press(:key_space), empty) == []
      assert Keymap.translate(press(:key_x), empty) == []
    end

    test "< and > ask the store to move the TODO a column, not to know statuses" do
      assert Keymap.translate(press(:key_comma, [:shift]), ctx()) ==
               [{TodoStore, :move_cursor_status, [-1]}]

      assert Keymap.translate(press(:key_dot, [:shift]), ctx()) ==
               [{TodoStore, :move_cursor_status, [1]}]
    end

    # QA Q-023: a step into Done finishes the TODO, so it asks as space does.
    test "> into Done on a TODO with open subtasks asks; < out of it never does" do
      parent = TidBitFactory.build(%{title: "parent", status: "blocked"})
      open = subtask(parent, "open child", nil)

      board = [
        {:untriaged, "Untriaged", [open]},
        {:in_progress, "In progress", []},
        {:blocked, "Blocked", [parent]},
        {:done, "Done", []},
        {:cancelled, "Cancelled", []}
      ]

      context = ctx(%{cursor: parent.uuid, all: [parent, open], board: board})

      assert Keymap.translate(press(:key_dot, [:shift]), context) ==
               [{ViewStore, :confirm_complete, [parent.uuid]}]

      assert Keymap.translate(press(:key_comma, [:shift]), context) ==
               [{TodoStore, :move_cursor_status, [-1]}]

      leaf = ctx(%{cursor: open.uuid, all: [parent, open], board: board})

      assert Keymap.translate(press(:key_dot, [:shift]), leaf) ==
               [{TodoStore, :move_cursor_status, [1]}]
    end

    test "choosing Done asks only when it would finish open subtasks" do
      parent = TidBitFactory.build(%{title: "parent", status: "in_progress"})
      open = subtask(parent, "open child", nil)
      all = [parent, open]

      assert Commands.set_status(all, parent.uuid, "done") ==
               [{ViewStore, :confirm_complete, [parent.uuid]}]

      assert Commands.set_status(all, parent.uuid, "blocked") ==
               [{TodoStore, :set_status, [parent.uuid, "blocked"]}]

      assert Commands.set_status(all, open.uuid, "done") ==
               [{TodoStore, :set_status, [open.uuid, "done"]}]

      finished = [parent, subtask(parent, "a", "done"), subtask(parent, "b", "cancelled")]

      assert Commands.set_status(finished, parent.uuid, "done") ==
               [{TodoStore, :set_status, [parent.uuid, "done"]}]
    end

    test "delete asks about the cursor's TODO without opening it when nothing is open" do
      assert Keymap.translate(press(:key_x), ctx()) ==
               [{ViewStore, :confirm_delete, ["todo-1"]}]

      assert Keymap.translate(
               press(:key_x),
               ctx(%{selected_uuid: "todo-9", all: [%{uuid: "todo-9"}]})
             ) ==
               [{ViewStore, :open_dialog, [:confirm_delete]}]
    end

    test "delete asks nothing when the open TODO was deleted elsewhere (QA B-398)" do
      vanished = ctx(%{selected_uuid: "todo-9", all: [%{uuid: "todo-1"}]})
      assert Keymap.translate(press(:key_x), vanished) == []
      # The TODO menu greys its Delete TODO on the same answer.
      assert Commands.actions(:delete_todo, vanished) == []
    end

    test "e edits nothing when the open TODO was deleted elsewhere (QA B-399)" do
      vanished = ctx(%{selected_uuid: "todo-9", all: [%{uuid: "todo-1"}]})
      assert Keymap.translate(press(:key_e), vanished) == []
      # The TODO menu greys its Edit TODO on the same answer.
      assert Commands.actions(:edit_todo, vanished) == []
    end

    test "e edits what is open, or opens the cursor and edits that" do
      open = ctx(%{selected_uuid: "todo-9", all: [%{uuid: "todo-9"}]})
      assert Keymap.translate(press(:key_e), open) == [{ViewStore, :set_editing, [true]}]

      assert Keymap.translate(press(:key_e), ctx()) == [
               {ViewStore, :open_details, ["todo-1"]},
               {ViewStore, :set_editing, [true]}
             ]
    end
  end

  describe "escape unwinds one layer at a time" do
    test "a dialog first" do
      context = ctx(%{dialog: :help, editing?: true, selected_uuid: "todo-9"})
      assert Keymap.translate(press(:key_esc), context) == [{ViewStore, :close_dialog, []}]
    end

    # QA B-067: it hides the similar titles beside it before closing itself.
    test "the New TODO dialog unwinds its own Esc, and nothing under it moves" do
      context = ctx(%{dialog: :new_todo, editing?: true, selected_uuid: "todo-9"})
      assert Keymap.translate(press(:key_esc), context) == []
    end

    # The editor unwinds its own Esc (the label band, then the edit), so
    # the root leaves it alone, as it does the New TODO dialog's (QA B-139).
    test "then the editor, which unwinds its own" do
      context = ctx(%{editing?: true, selected_uuid: "todo-9"})
      assert Keymap.translate(press(:key_esc), context) == []
    end

    test "then the search field" do
      assert Keymap.translate(press(:key_esc), ctx(%{focus: :search})) ==
               [{ViewStore, :set_focus, [:list]}]
    end

    test "then the details pane, and finally nothing" do
      assert Keymap.translate(press(:key_esc), ctx(%{selected_uuid: "todo-9"})) ==
               [{ViewStore, :close_details, []}]

      assert Keymap.translate(press(:key_esc), ctx()) == []
    end

    # QA B-058, Q-016's answer: "On the list, with nothing open and a search
    # active, Esc clears the search."
    test "then, on the list, an active search" do
      searching = ctx(%{search: "cobalt"})
      assert Keymap.translate(press(:key_esc), searching) == [{TodoStore, :set_search, [""]}]

      assert Keymap.translate(press(:key_esc), %{searching | focus: :search}) ==
               [{ViewStore, :set_focus, [:list]}]

      assert Keymap.translate(press(:key_esc), %{searching | selected_uuid: "todo-9"}) ==
               [{ViewStore, :close_details, []}]

      assert Keymap.translate(press(:key_esc), %{searching | mode: :kanban}) == []
    end
  end

  describe "scope" do
    test "a dialog swallows everything except the global commands" do
      context = ctx(%{dialog: :help})
      assert Keymap.translate(press(:key_j), context) == []
      assert Keymap.translate(press(:key_n), context) == []
      assert Keymap.translate(press(:key_esc), context) == [{ViewStore, :close_dialog, []}]
    end

    test "a focused search field keeps its own keys" do
      context = ctx(%{focus: :search})
      assert Keymap.translate(press(:key_j), context) == []
      assert Keymap.translate(press(:key_n), context) == []
    end

    # QA B-011 (the user, U-002): "pressing the key `?` should basically never
    # bring up help". Help is a menubar menu now, with no key at all.
    test "? does nothing anywhere" do
      for context <- [
            ctx(),
            ctx(%{mode: :kanban}),
            ctx(%{mode: :calendar}),
            ctx(%{focus: :details, selected_uuid: "todo-1"}),
            ctx(%{dialog: :confirm_delete})
          ] do
        assert Keymap.translate(press(:key_slash, [:shift]), context) == []
      end

      refute Enum.any?(Commands.all(), &(&1.id == :help and &1.keys != []))
    end

    # QA B-002: a real keyboard sends each character as a key press as well as
    # a codepoint, so the root sees every key a text field is given.
    test "a field taking text keeps every printable key, even the global ?" do
      typing = [
        ctx(%{focus: :search}),
        ctx(%{focus: :subtask, selected_uuid: "todo-1"}),
        ctx(%{focus: :parent_pick, selected_uuid: "todo-1"}),
        ctx(%{focus: :details, selected_uuid: "todo-1", editing?: true}),
        ctx(%{focus: :dialog, dialog: :new_todo})
      ]

      keys = [
        press(:key_slash, [:shift]),
        press(:key_j),
        press(:key_x),
        press(:key_e),
        press(:key_n),
        press(:key_c),
        press(:key_space),
        press(:key_enter),
        press(:key_tab),
        press(:key_delete),
        press(:key_home),
        press(:key_comma, [:shift]),
        press(:key_dot, [:shift])
      ]

      for context <- typing, key <- keys do
        assert Keymap.translate(key, context) == [],
               "#{inspect(key)} acted while typing in #{inspect(context.focus)}"
      end
    end

    test "escape still leaves whichever field is taking text" do
      assert Keymap.translate(press(:key_esc), ctx(%{focus: :search})) ==
               [{ViewStore, :set_focus, [:list]}]

      # Leaving the subtask field comes before closing the pane it sits in.
      assert Keymap.translate(press(:key_esc), ctx(%{focus: :subtask, selected_uuid: "todo-1"})) ==
               [{ViewStore, :set_focus, [:list]}]

      # So does make subtask of…, which has a focus of its own (QA B-196).
      assert Keymap.translate(
               press(:key_esc),
               ctx(%{focus: :parent_pick, selected_uuid: "todo-1"})
             ) == [{ViewStore, :set_focus, [:list]}]

      # The editor's fields: the pane cancels, after closing the label band (QA B-139).
      editing = ctx(%{focus: :details, selected_uuid: "todo-1", editing?: true})
      assert Keymap.translate(press(:key_esc), editing) == []

      assert Keymap.translate(press(:key_esc), ctx(%{focus: :dialog, dialog: :confirm_delete})) ==
               [{ViewStore, :close_dialog, []}]
    end
  end

  describe "key handling" do
    test "releases are ignored, repeats are honoured" do
      assert Keymap.translate({:key_j, 0, []}, ctx()) == []
      assert Keymap.translate({:key_j, 2, []}, ctx()) != []
    end

    # Holding space flipped completion at the repeat rate, and holding Enter
    # to create a TODO sent the trailing repeats to the list, which opened
    # whatever the cursor was on (QA B-017). Only movement repeats.
    test "only movement honours key repeat; one-shot commands act on the press" do
      for key <- [:key_j, :key_k, :key_down, :key_up, :key_pagedown, :key_pageup] do
        assert Keymap.translate({key, 2, []}, ctx()) != [], "#{key} should repeat"
      end

      assert Keymap.translate({:key_l, 2, []}, ctx(%{mode: :kanban})) != []

      for {key, mods} <- [
            {:key_space, []},
            {:key_enter, []},
            {:key_x, []},
            {:key_e, []},
            {:key_n, []},
            {:key_tab, []},
            {:key_dot, [:shift]}
          ] do
        assert Keymap.translate({key, 1, mods}, ctx()) != [], "#{key} should act on the press"
        assert Keymap.translate({key, 2, mods}, ctx()) == [], "#{key} should not repeat"
      end

      # A held Esc unwinds one layer, not every layer.
      dialog = ctx(%{dialog: :help})
      assert Keymap.translate({:key_esc, 1, []}, dialog) != []
      assert Keymap.translate({:key_esc, 2, []}, dialog) == []
    end

    # Merlinex hosts this list and searches with Ctrl+F everywhere else; a
    # Ctrl+F that ran nothing left the query to the list's keys (M-394).
    test "Ctrl+F searches as / does, but not while a field takes text" do
      assert Keymap.translate(press(:key_f, [:ctrl]), ctx()) == [{ViewStore, :set_focus, [:search]}]

      assert Keymap.translate(press(:key_f, [:ctrl]), ctx(%{mode: :kanban})) ==
               [{ViewStore, :set_focus, [:search]}]

      assert Keymap.translate(press(:key_f, [:ctrl]), ctx(%{dialog: :confirm_delete})) == []
      assert Keymap.translate(press(:key_f, [:ctrl]), ctx(%{editing?: true})) == []
      assert Keymap.translate(press(:key_f), ctx()) == []
    end

    test "modifiers are compared as a set, not a list order" do
      assert Keymap.find_command(:key_comma, [:shift], ctx(%{mode: :kanban})).id == :status_left
      assert Keymap.find_command(:key_slash, [], ctx()).id == :search
    end

    # The cairo-gtk driver reports Caps Lock in the modifiers, and GLFW does
    # too once lock-key mods are enabled (QA B-016). A lock is not a chord.
    test "caps lock and num lock do not stop a shortcut matching" do
      assert Keymap.find_command(:key_j, [:caps_lock], ctx()).id ==
               Keymap.find_command(:key_j, [], ctx()).id

      assert Keymap.find_command(:key_esc, [:num_lock], ctx()) != nil

      assert Keymap.find_command(
               :key_comma,
               [:shift, :caps_lock, :num_lock],
               ctx(%{mode: :kanban})
             ).id ==
               :status_left
    end

    test "unknown keys produce no actions" do
      assert Keymap.translate(press(:key_q), ctx()) == []
      assert Keymap.translate(press(:key_g, [:ctrl]), ctx()) == []
    end
  end

  describe "the command table" do
    test "every command has a unique id, a scope and help text, and keys or none" do
      commands = Commands.all()
      ids = Enum.map(commands, & &1.id)
      assert ids == Enum.uniq(ids)

      for command <- commands do
        assert command.scope != [], "#{command.id} has no scope"
        assert is_binary(command.label) and command.label != ""
        assert is_binary(command.description) and command.description != ""

        # A key and its rendering come together, or a menu-only command has
        # neither.
        if command.keys == [] do
          assert is_nil(command.shortcut), "#{command.id} shows a shortcut it does not have"
        else
          assert is_binary(command.shortcut) and command.shortcut != ""
        end
      end
    end

    test "every command dispatches — the help cannot advertise a no-op binding" do
      # Contexts chosen so that every command's preconditions are met.
      context =
        ctx(%{
          selected_uuid: "todo-9",
          mode: :kanban,
          all: [TidBitFactory.build(%{uuid: "todo-9"}), TidBitFactory.build(%{uuid: "todo-1"})]
        })

      # → and ← need a parent row under the cursor: a shut one, an open one.
      rows = fn caret -> [%{uuid: "todo-1", depth: 0, caret: caret, loop?: false}] end

      for command <- Commands.all(), command.id != :escape do
        context =
          case command.id do
            :expand_row -> %{context | mode: :list} |> Map.put(:rows, rows.(:collapsed))
            :collapse_row -> %{context | mode: :list} |> Map.put(:rows, rows.(:expanded))
            _other -> context
          end

        assert Commands.actions(command.id, context) != [],
               "#{command.id} appears in the help but does nothing"
      end
    end

    test "the help overlay lists every shortcut, and only shortcuts" do
      lines = Commands.shortcut_lines()
      keyed = Enum.filter(Commands.all(), &(&1.keys != []))
      assert length(lines) == length(keyed)

      for command <- keyed do
        assert Enum.any?(lines, &String.contains?(&1, command.label))
      end
    end

    test "fetch! raises on an unknown id" do
      assert Commands.fetch!(:help).label == "Keyboard shortcuts"
      assert_raise ArgumentError, fn -> Commands.fetch!(:nope) end
    end
  end

  # QA B-296: the calendar draws no list, yet focus stays `:list` behind it,
  # so `space` completed a TODO the calendar doesn't show.
  describe "in the calendar" do
    test "keys that act on the list's cursor do nothing" do
      context = ctx(%{mode: :calendar, cursor: "todo-1"})

      for key <- [
            press(:key_space),
            press(:key_dot, [:shift]),
            press(:key_comma, [:shift]),
            press(:key_j),
            press(:key_k),
            press(:key_down),
            press(:key_home),
            press(:key_end),
            press(:key_pagedown),
            press(:key_enter),
            press(:key_x),
            press(:key_delete),
            press(:key_e),
            press(:key_h),
            press(:key_l)
          ] do
        assert Keymap.translate(key, context) == [], "#{inspect(key)} acted in the calendar"
      end
    end

    test "c, Tab, n and / still act, and the open pane keeps e and x" do
      context = ctx(%{mode: :calendar})
      assert Keymap.translate(press(:key_c), context) == [{ViewStore, :toggle_calendar, []}]
      assert Keymap.translate(press(:key_tab), context) == [{ViewStore, :toggle_mode, []}]
      assert Keymap.translate(press(:key_n), context) == [{ViewStore, :open_dialog, [:new_todo]}]

      assert Keymap.translate(press(:key_slash), context) ==
               [{ViewStore, :set_focus, [:search]}]

      pane =
        ctx(%{
          mode: :calendar,
          focus: :details,
          selected_uuid: "todo-1",
          all: [%{uuid: "todo-1"}]
        })

      assert Keymap.translate(press(:key_e), pane) == [{ViewStore, :set_editing, [true]}]

      assert Keymap.translate(press(:key_x), pane) == [
               {ViewStore, :open_dialog, [:confirm_delete]}
             ]
    end

    # QA F-009 (T-74): the TODO menu runs `Commands.actions/2` by mouse, so
    # the guard is in the command, not only in the keymap's scope.
    test "the TODO menu's cursor commands do nothing with no TODO open" do
      cancelled = TidBitFactory.build(%{uuid: "todo-1", status: "cancelled"})
      shut = ctx(%{mode: :calendar, cursor: "todo-1", all: [cancelled]})

      for focus <- [:list, :details],
          id <-
            [:open_details, :edit_todo, :toggle_complete, :delete_todo] ++
              [:status_left, :status_right] do
        assert Commands.actions(id, %{shut | focus: focus}) == [],
               "#{id} acted in the calendar with nothing open (focus #{focus})"
      end
    end

    # Q-109 b (T-94): the menu's heading names the TODO open in the pane, and
    # its rows and their keys act on that TODO, never on the hidden cursor.
    test "with a TODO open, the TODO menu and its keys act on it, not on the hidden cursor" do
      open = TidBitFactory.build(%{uuid: "open-1", status: "todo"})
      hidden = TidBitFactory.build(%{uuid: "cursor-1", status: "cancelled"})

      context =
        ctx(%{mode: :calendar, cursor: "cursor-1", selected_uuid: "open-1", all: [open, hidden]})

      for focus <- [:list, :details] do
        context = %{context | focus: focus}

        assert Commands.actions(:toggle_complete, context) ==
                 [{TodoStore, :toggle_complete, ["open-1"]}]

        assert Commands.actions(:open_details, context) == [
                 {ViewStore, :open_details, ["open-1"]}
               ]

        assert Commands.actions(:edit_todo, context) == [{ViewStore, :set_editing, [true]}]

        assert Commands.actions(:delete_todo, context) ==
                 [{ViewStore, :open_dialog, [:confirm_delete]}]

        assert Commands.actions(:status_left, context) == []
        assert Commands.actions(:status_right, context) == []

        assert Keymap.translate(press(:key_space), context) ==
                 [{TodoStore, :toggle_complete, ["open-1"]}],
               "space (focus #{focus})"

        assert Keymap.translate(press(:key_enter), context) ==
                 [{ViewStore, :open_details, ["open-1"]}]

        assert Keymap.translate(press(:key_e), context) == [{ViewStore, :set_editing, [true]}]

        assert Keymap.translate(press(:key_x), context) ==
                 [{ViewStore, :open_dialog, [:confirm_delete]}]

        for key <- [press(:key_j), press(:key_dot, [:shift]), press(:key_comma, [:shift])] do
          assert Keymap.translate(key, context) == [], "#{inspect(key)} acted (focus #{focus})"
        end
      end
    end

    test "an open TODO another client deleted leaves the menu's commands nothing to act on" do
      context = ctx(%{mode: :calendar, selected_uuid: "gone-1", all: []})

      for id <- [:edit_todo, :toggle_complete, :delete_todo] do
        assert Commands.actions(id, context) == [], "#{id} acted on a deleted TODO"
      end
    end

    test "the menu's commands still act on the list and the board, and on the calendar's pane" do
      for mode <- [:list, :kanban] do
        assert Commands.actions(:toggle_complete, ctx(%{mode: mode})) != [], inspect(mode)
        assert Commands.actions(:delete_todo, ctx(%{mode: mode})) != [], inspect(mode)
      end

      pane = ctx(%{mode: :calendar, focus: :details, selected_uuid: "todo-1"})

      assert Commands.actions(:delete_todo, pane) == [
               {ViewStore, :open_dialog, [:confirm_delete]}
             ]

      assert Commands.actions(:edit_todo, pane) == [{ViewStore, :set_editing, [true]}]
    end
  end
end
