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

    test "an empty list stays empty" do
      assert Cursor.move("a", [], :down) == nil
    end

    test "left and right do nothing in a flat list", %{list: list} do
      assert Cursor.move("c", list, :left) == "c"
      assert Cursor.move("c", list, :right) == "c"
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
  end

  test "index_of/2 reports the row or nil" do
    list = todos(~w(a b c))
    assert Cursor.index_of(list, "b") == 1
    assert Cursor.index_of(list, "zz") == nil
    assert Cursor.index_of(list, nil) == nil
  end
end
