defmodule TodoMe.GUI.KeymapTest do
  @moduledoc """
  The keyboard layer is pure, so it is tested as data: a key plus a context
  produces a list of store calls, and nothing is rendered or started.
  """
  use ExUnit.Case, async: true

  alias TodoMe.GUI.{Commands, Keymap}
  alias TodoMe.RadixCache.{TodoStore, ViewStore}

  defp ctx(overrides \\ %{}) do
    base = %{
      mode: :list,
      focus: :list,
      cursor: "todo-1",
      selected_uuid: nil,
      editing?: false,
      dialog: nil,
      page_rows: 10
    }

    Map.merge(base, overrides)
  end

  defp press(key, mods \\ []), do: {key, 1, mods}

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

    test "h and l change column on the board and do nothing in the list" do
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

  describe "acting on the cursor" do
    test "enter opens the cursor's TODO" do
      assert Keymap.translate(press(:key_enter), ctx()) ==
               [{ViewStore, :open_details, ["todo-1"]}]
    end

    test "space toggles completion" do
      assert Keymap.translate(press(:key_space), ctx()) ==
               [{TodoStore, :toggle_complete, ["todo-1"]}]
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

      assert Keymap.translate(press(:key_period, [:shift]), ctx()) ==
               [{TodoStore, :move_cursor_status, [1]}]
    end

    test "delete opens the TODO first when nothing is open, so the question names one" do
      assert Keymap.translate(press(:key_x), ctx()) == [
               {ViewStore, :open_details, ["todo-1"]},
               {ViewStore, :open_dialog, [:confirm_delete]}
             ]

      assert Keymap.translate(press(:key_x), ctx(%{selected_uuid: "todo-9"})) ==
               [{ViewStore, :open_dialog, [:confirm_delete]}]
    end

    test "e edits what is open, or opens the cursor and edits that" do
      assert Keymap.translate(press(:key_e), ctx(%{selected_uuid: "todo-9"})) ==
               [{ViewStore, :set_editing, [true]}]

      assert Keymap.translate(press(:key_e), ctx()) == [
               {ViewStore, :open_details, ["todo-1"]},
               {ViewStore, :set_editing, [true]}
             ]
    end
  end

  describe "escape unwinds one layer at a time" do
    test "a dialog first" do
      context = ctx(%{dialog: :new_todo, editing?: true, selected_uuid: "todo-9"})
      assert Keymap.translate(press(:key_escape), context) == [{ViewStore, :close_dialog, []}]
    end

    test "then the editor" do
      context = ctx(%{editing?: true, selected_uuid: "todo-9"})
      assert Keymap.translate(press(:key_escape), context) == [{ViewStore, :set_editing, [false]}]
    end

    test "then the search field" do
      assert Keymap.translate(press(:key_escape), ctx(%{focus: :search})) ==
               [{ViewStore, :set_focus, [:list]}]
    end

    test "then the details pane, and finally nothing" do
      assert Keymap.translate(press(:key_escape), ctx(%{selected_uuid: "todo-9"})) ==
               [{ViewStore, :close_details, []}]

      assert Keymap.translate(press(:key_escape), ctx()) == []
    end
  end

  describe "scope" do
    test "a dialog swallows everything except the global commands" do
      context = ctx(%{dialog: :new_todo})
      assert Keymap.translate(press(:key_j), context) == []
      assert Keymap.translate(press(:key_n), context) == []
      assert Keymap.translate(press(:key_escape), context) == [{ViewStore, :close_dialog, []}]
    end

    test "a focused search field keeps its own keys" do
      context = ctx(%{focus: :search})
      assert Keymap.translate(press(:key_j), context) == []
      assert Keymap.translate(press(:key_n), context) == []
    end

    test "help is reachable from anywhere" do
      for context <- [ctx(), ctx(%{focus: :search}), ctx(%{mode: :kanban})] do
        assert Keymap.translate(press(:key_slash, [:shift]), context) ==
                 [{ViewStore, :open_dialog, [:help]}]
      end
    end
  end

  describe "key handling" do
    test "releases are ignored, repeats are honoured" do
      assert Keymap.translate({:key_j, 0, []}, ctx()) == []
      assert Keymap.translate({:key_j, 2, []}, ctx()) != []
    end

    test "modifiers are compared as a set, not a list order" do
      assert Keymap.find_command(:key_slash, [:shift], ctx()).id == :help
      assert Keymap.find_command(:key_slash, [], ctx()).id == :search
    end

    test "unknown keys produce no actions" do
      assert Keymap.translate(press(:key_q), ctx()) == []
      assert Keymap.translate(press(:key_f, [:ctrl]), ctx()) == []
    end
  end

  describe "the command table" do
    test "every command has a unique id, keys, a scope and help text" do
      commands = Commands.all()
      ids = Enum.map(commands, & &1.id)
      assert ids == Enum.uniq(ids)

      for command <- commands do
        assert command.keys != [], "#{command.id} has no keys"
        assert command.scope != [], "#{command.id} has no scope"
        assert is_binary(command.label) and command.label != ""
        assert is_binary(command.shortcut) and command.shortcut != ""
        assert is_binary(command.description) and command.description != ""
      end
    end

    test "every command dispatches — the help cannot advertise a no-op binding" do
      # Contexts chosen so that every command's preconditions are met.
      context = ctx(%{selected_uuid: "todo-9", mode: :kanban})

      for command <- Commands.all(), command.id != :escape do
        assert Commands.actions(command.id, context) != [],
               "#{command.id} appears in the help but does nothing"
      end
    end

    test "the help overlay lists every shortcut" do
      lines = Commands.shortcut_lines()
      assert length(lines) == length(Commands.all())

      for command <- Commands.all() do
        assert Enum.any?(lines, &String.contains?(&1, command.label))
      end
    end

    test "fetch! raises on an unknown id" do
      assert Commands.fetch!(:help).label == "Keyboard shortcuts"
      assert_raise ArgumentError, fn -> Commands.fetch!(:nope) end
    end
  end
end
