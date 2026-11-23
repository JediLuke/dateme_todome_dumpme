defmodule TodoMe.Core.CursorTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Cursor
  alias TodoMe.TestSupport.TidBitFactory

  defp todo(title), do: TidBitFactory.build(%{uuid: title, title: title})
  defp todos(titles), do: Enum.map(titles, &todo/1)

  defp board(pairs) do
    Enum.map(pairs, fn {key, titles} ->
      {key, key |> Atom.to_string() |> String.capitalize(), todos(titles)}
    end)
  end

  describe "resolve/2" do
    test "an empty collection has no cursor" do
      assert Cursor.resolve("a", []) == nil
      assert Cursor.resolve(nil, []) == nil
    end

    test "no cursor lands on the first row" do
      assert Cursor.resolve(nil, todos(~w(a b c))) == "a"
    end

    test "a still-present cursor is kept" do
      assert Cursor.resolve("b", todos(~w(a b c))) == "b"
    end

    test "a vanished cursor falls back to the first row" do
      assert Cursor.resolve("zz", todos(~w(a b c))) == "a"
    end
  end

  describe "resolve/3 keeps the position of a vanished cursor" do
    test "lands on whatever now occupies the old index" do
      before = todos(~w(a b c d))
      # `b` completed out of the filter; the cursor should land on `c`, which
      # took its place, not jump back to `a`.
      assert Cursor.resolve("b", todos(~w(a c d)), before) == "c"
    end

    test "lands on the row that followed it, even when rows above it went too" do
      # QA B-094: Delete all on a parent whose subtasks sort above it took three
      # rows at once; the old index then pointed two rows past its neighbour.
      before = todos(~w(a b c d e f))
      assert Cursor.resolve("d", todos(~w(a c e f)), before) == "e"
    end

    test "skips a following row that went with it, then falls back to the one before" do
      before = todos(~w(a b c d e))
      assert Cursor.resolve("b", todos(~w(a d e)), before) == "d"
      assert Cursor.resolve("c", todos(~w(a b)), before) == "b"
    end

    test "clamps when the old index is past the end" do
      before = todos(~w(a b c d))
      assert Cursor.resolve("d", todos(~w(a b)), before) == "b"
    end

    test "falls back to the first row when the cursor was never in the previous list" do
      assert Cursor.resolve("zz", todos(~w(a b)), todos(~w(a b))) == "a"
    end

    test "empties to nil" do
      assert Cursor.resolve("a", [], todos(~w(a b))) == nil
    end
  end

  describe "move/3 in a flat list" do
    setup do: %{list: todos(~w(a b c d e))}

    test "down and up step one row", %{list: list} do
      assert Cursor.move("a", list, :down) == "b"
      assert Cursor.move("b", list, :up) == "a"
    end

    test "movement clamps instead of wrapping", %{list: list} do
      assert Cursor.move("a", list, :up) == "a"
      assert Cursor.move("e", list, :down) == "e"
    end

    test "first and last jump to the ends", %{list: list} do
      assert Cursor.move("c", list, :first) == "a"
      assert Cursor.move("c", list, :last) == "e"
    end

    test "paging moves by the row count and clamps", %{list: list} do
      assert Cursor.move("a", list, {:page, :down, 3}) == "d"
      assert Cursor.move("d", list, {:page, :up, 3}) == "a"
      assert Cursor.move("d", list, {:page, :down, 100}) == "e"
    end

    test "a nil cursor starts from the top", %{list: list} do
      assert Cursor.move(nil, list, :down) == "a"
    end

    # QA B-163: End with no cursor landed on the first row.
    test "End with a nil cursor goes to the last row", %{list: list} do
      assert Cursor.move(nil, list, :last) == "e"
      assert Cursor.move(nil, list, :first) == "a"
    end

    # QA B-056: a subtask opened from its parent's pane while the filter
    # hides it leaves the cursor off the visible list; `j` then skipped row 1.
    test "a cursor not in the list starts from the top", %{list: list} do
      assert Cursor.move("hidden", list, :down) == "a"
      assert Cursor.move("hidden", list, :up) == "a"
      assert Cursor.move("hidden", list, {:page, :down, 3}) == "a"
      assert Cursor.move("hidden", list, :last) == "e"
    end

    test "an empty list stays empty" do
      assert Cursor.move("a", [], :down) == nil
    end

    test "left and right do nothing in a flat list", %{list: list} do
      assert Cursor.move("c", list, :left) == "c"
      assert Cursor.move("c", list, :right) == "c"
    end
  end

  describe "move/4 from a cursor hidden under a drawn row (QA B-264)" do
    setup do
      %{list: todos(~w(a b c d e))}
    end

    test "down goes past the row it sits under, up lands on it", %{list: list} do
      assert Cursor.move("hidden", list, :down, "c") == "d"
      assert Cursor.move("hidden", list, :up, "c") == "c"
    end

    test "pages count from there and clamp", %{list: list} do
      assert Cursor.move("hidden", list, {:page, :down, 2}, "b") == "d"
      assert Cursor.move("hidden", list, {:page, :up, 2}, "d") == "c"
      assert Cursor.move("hidden", list, :down, "e") == "e"
      assert Cursor.move("hidden", list, {:page, :up, 9}, "b") == "a"
    end

    test "without a drawn row, or for a drawn cursor, it is move/3", %{list: list} do
      assert Cursor.move("hidden", list, :down, nil) == "a"
      assert Cursor.move("hidden", list, :down, "gone") == "a"
      assert Cursor.move("b", list, :down, "d") == "c"
      assert Cursor.move("hidden", list, :last, "b") == "e"
      assert Cursor.move("hidden", [], :down, "b") == nil
    end

    test "hidden_under/3 names the shut row above a hidden cursor, only" do
      all = [
        TidBitFactory.build(%{uuid: "p", title: "p"}),
        TidBitFactory.build(%{
          uuid: "c",
          title: "c",
          links: [%{uuid: "p", kind: "subtask_of"}]
        })
      ]

      row = fn uuid, caret -> %{uuid: uuid, caret: caret, loop?: false, more_levels: 0} end

      assert Cursor.hidden_under("c", [row.("p", :collapsed)], all) == "p"
      # Open over it: a query hid it, so B-123's first row stands.
      assert Cursor.hidden_under("c", [row.("p", :expanded)], all) == nil
      assert Cursor.hidden_under("c", [row.("p", :expanded), row.("c", :none)], all) == nil
      assert Cursor.hidden_under("c", [], all) == nil
      assert Cursor.hidden_under(nil, [row.("p", :collapsed)], all) == nil
    end
  end

  describe "moved_step/4 after a write re-sorted the cursor (T-161)" do
    setup do
      # "b" sat between "a" and "c"; a re-sort took it to the foot.
      %{list: todos(~w(a c d b))}
    end

    test "j takes the row that followed its old place, k the one before it", %{list: list} do
      moved = {"b", "a", "c"}
      assert Cursor.moved_step("b", list, :down, moved) == "c"
      assert Cursor.moved_step("b", list, :up, moved) == "a"
    end

    test "a row that was first has no row before it: k steps as usual", %{list: list} do
      assert Cursor.moved_step("b", list, :down, {"b", nil, "c"}) == "c"
      assert Cursor.moved_step("b", list, :up, {"b", nil, "c"}) == nil
    end

    test "a neighbour no longer drawn steps from the new place", %{list: list} do
      assert Cursor.moved_step("b", list, :down, {"b", "a", "gone"}) == nil
    end

    test "another cursor, another move or no record steps as usual", %{list: list} do
      assert Cursor.moved_step("d", list, :down, {"b", "a", "c"}) == nil
      assert Cursor.moved_step("b", list, :last, {"b", "a", "c"}) == nil
      assert Cursor.moved_step("b", list, {:page, :down, 5}, {"b", "a", "c"}) == nil
      assert Cursor.moved_step("b", list, :down, nil) == nil
      assert Cursor.moved_step(nil, list, :down, nil) == nil
    end
  end

  describe "move_board/3" do
    setup do
      %{
        board:
          board(
            untriaged: ~w(u1 u2 u3),
            in_progress: ~w(p1),
            blocked: [],
            done: ~w(d1 d2)
          )
      }
    end

    test "up and down walk the current column", %{board: b} do
      assert Cursor.move_board("u1", b, :down) == "u2"
      assert Cursor.move_board("u2", b, :up) == "u1"
      assert Cursor.move_board("u3", b, :down) == "u3"
    end

    test "right keeps the row when the next column is long enough", %{board: b} do
      assert Cursor.move_board("u1", b, :right) == "p1"
    end

    test "right lands on the last card when the next column is shorter", %{board: b} do
      assert Cursor.move_board("u3", b, :right) == "p1"
    end

    test "empty columns are skipped rather than stranding the cursor", %{board: b} do
      assert Cursor.move_board("p1", b, :right) == "d1"
    end

    test "moving past the end of the board keeps the cursor put", %{board: b} do
      assert Cursor.move_board("u1", b, :left) == "u1"
      assert Cursor.move_board("d1", b, :right) == "d1"
    end

    test "an unknown cursor lands on the first card of the first non-empty column", %{board: b} do
      assert Cursor.move_board(nil, b, :down) == "u1"
      assert Cursor.move_board("gone", b, :up) == "u1"
    end

    # QA B-236: End with no cursor landed on the first card, as B-163 did in
    # the list.
    test "End with no cursor goes to the last card of the first non-empty column",
         %{board: b} do
      assert Cursor.move_board(nil, b, :last) == "u3"
      assert Cursor.move_board(nil, b, :first) == "u1"
      assert Cursor.move_board(nil, board(untriaged: [], done: ~w(d1 d2)), :last) == "d2"
    end

    test "an entirely empty board has no cursor" do
      empty = board(untriaged: [], done: [])
      assert Cursor.move_board(nil, empty, :down) == nil
    end
  end

  describe "column_of/2 and adjacent_column/3" do
    setup do
      %{board: board(untriaged: ~w(u1), in_progress: ~w(p1), blocked: [], done: ~w(d1))}
    end

    test "column_of finds the column key", %{board: b} do
      assert Cursor.column_of("p1", b) == :in_progress
      assert Cursor.column_of("nope", b) == nil
      assert Cursor.column_of(nil, b) == nil
    end

    test "adjacent_column steps by key, including through empty columns", %{board: b} do
      assert Cursor.adjacent_column("u1", b, 1) == :in_progress
      assert Cursor.adjacent_column("p1", b, 1) == :blocked
      assert Cursor.adjacent_column("p1", b, -1) == :untriaged
    end

    test "adjacent_column returns nil at the edges so no write happens", %{board: b} do
      assert Cursor.adjacent_column("u1", b, -1) == nil
      assert Cursor.adjacent_column("d1", b, 1) == nil
      assert Cursor.adjacent_column("nope", b, 1) == nil
    end

    # QA B-285: a waiting TODO is drawn in Blocked whatever its status
    # (B-275 piece 4a), but `<`/`>` step from its own status, as before.
    test "a TODO drawn in Blocked only because it waits steps from its own status" do
      waiting = TidBitFactory.build(%{uuid: "w1", title: "w1", status: "in_progress"})
      parked = TidBitFactory.build(%{uuid: "b1", title: "b1", status: "blocked"})

      b = [
        {:untriaged, "Untriaged", []},
        {:in_progress, "In progress", []},
        {:blocked, "Blocked", [waiting, parked]},
        {:done, "Done", []}
      ]

      assert Cursor.adjacent_column("w1", b, 1) == :blocked
      assert Cursor.adjacent_column("w1", b, -1) == :untriaged
      assert Cursor.adjacent_column("b1", b, 1) == :done
      assert Cursor.adjacent_column("b1", b, -1) == :in_progress
    end
  end

  test "index_of/2 reports the row or nil" do
    list = todos(~w(a b c))
    assert Cursor.index_of(list, "b") == 1
    assert Cursor.index_of(list, "zz") == nil
    assert Cursor.index_of(list, nil) == nil
  end
end
