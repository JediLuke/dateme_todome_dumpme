defmodule TodoMe.Core.Cursor do
  @moduledoc """
  Pure cursor arithmetic for keyboard navigation.

  The cursor is a uuid, never an index. Indices go stale the moment a filter,
  a search or an external write changes the collection underneath them, and
  the resulting "selection jumped somewhere else" bug is the reason flamelex's
  keyboard plan never shipped. A uuid either still exists in the list or it
  does not, and `resolve/2` decides what happens when it does not.

  Two shapes are navigated: a flat list (list mode) and a board — an ordered
  list of `{column_key, title, todos}` (kanban mode), where `:up`/`:down` move
  within a column and `:left`/`:right` move between columns, keeping the row
  index where possible.

  Everything here takes and returns plain data so it can be tested without a
  store, a scene or a memex.
  """

  alias TodoMe.Core.Kanban

  @type todo :: %Memelex.TidBit{}
  @type board :: [{atom(), String.t(), [todo()]}]
  @type direction ::
          :up | :down | :first | :last | :left | :right | {:page, :up | :down, pos_integer()}

  @doc """
  Keeps a cursor valid after the collection changed.

  A cursor that still exists is kept. One that vanished (completed out of the
  filter, deleted, filtered away) falls back to whatever now occupies its old
  position, so navigating a list while it churns underneath you does not throw
  you back to the top. `nil` when there is nothing to point at.
  """
  @spec resolve(uuid :: binary() | nil, todos :: [todo()]) :: binary() | nil
  def resolve(_uuid, []), do: nil
  def resolve(nil, [first | _]), do: first.uuid

  def resolve(uuid, todos) do
    if Enum.any?(todos, &(&1.uuid == uuid)), do: uuid, else: hd(todos).uuid
  end

  @doc """
  As `resolve/2`, but keeps the *position* of a vanished cursor.

  `previous` is the list the cursor was last valid in. If the cursor is gone
  from `todos`, it lands on the first TODO after it in `previous` that is
  still there, or failing that the nearest one before it, which is what makes
  "complete the item under the cursor, then complete the next one" work
  without moving the hand. Following the neighbour rather than the old index
  matters when several rows go at once: Delete all on a parent whose subtasks
  sort above it (QA B-094).
  """
  @spec resolve(uuid :: binary() | nil, todos :: [todo()], previous :: [todo()]) :: binary() | nil
  def resolve(uuid, todos, previous) do
    cond do
      todos == [] -> nil
      is_nil(uuid) -> hd(todos).uuid
      Enum.any?(todos, &(&1.uuid == uuid)) -> uuid
      true -> at_previous_index(uuid, todos, previous)
    end
  end

  defp at_previous_index(uuid, todos, previous) do
    case index_of(previous, uuid) do
      nil ->
        hd(todos).uuid

      index ->
        {before, [_gone | after_it]} = Enum.split(previous, index)
        still_here = MapSet.new(todos, & &1.uuid)

        case Enum.find(after_it ++ Enum.reverse(before), &MapSet.member?(still_here, &1.uuid)) do
          %{uuid: neighbour} -> neighbour
          nil -> Enum.at(todos, min(index, length(todos) - 1)).uuid
        end
    end
  end

  @doc """
  Moves the cursor through a flat list.

  Movement clamps rather than wraps: hitting the end of a list and silently
  reappearing at the top loses your place in a long list, and both flamelex's
  plan and merlinex's list behave this way.
  """
  @spec move(uuid :: binary() | nil, todos :: [todo()], direction()) :: binary() | nil
  def move(_uuid, [], _direction), do: nil
  # Nothing selected yet: any movement key lands on the first row rather than
  # stepping off an imaginary row zero. End is not a step: it means the last
  # row wherever the cursor is, as it does for a cursor off the list (QA B-163).
  def move(nil, todos, :last), do: List.last(todos).uuid
  def move(nil, [first | _], _direction), do: first.uuid
  def move(uuid, todos, :first), do: resolve_or(uuid, todos, fn _ -> 0 end)
  def move(uuid, todos, :last), do: resolve_or(uuid, todos, fn _ -> length(todos) - 1 end)
  def move(uuid, todos, :up), do: step(uuid, todos, -1)
  def move(uuid, todos, :down), do: step(uuid, todos, 1)
  def move(uuid, todos, {:page, :up, rows}), do: step(uuid, todos, -max(rows, 1))
  def move(uuid, todos, {:page, :down, rows}), do: step(uuid, todos, max(rows, 1))
  def move(uuid, todos, direction) when direction in [:left, :right], do: resolve(uuid, todos)

  @doc """
  Like `move/3`, for a cursor that isn't drawn but has a place in the list:
  `under` is the drawn row it sits just beneath (its nearest drawn ancestor,
  when a shut caret hides it). A step down goes past that row and a step up
  lands on it; it used to jump to the first row (QA B-264).
  """
  @spec move(binary() | nil, [todo()], direction(), binary() | nil) :: binary() | nil
  def move(uuid, todos, direction, under) do
    case {index_of(todos, uuid), index_of(todos, under), direction} do
      {nil, at, :down} when is_integer(at) -> pick(todos, at + 1)
      {nil, at, :up} when is_integer(at) -> pick(todos, at)
      {nil, at, {:page, :down, rows}} when is_integer(at) -> pick(todos, at + max(rows, 1))
      {nil, at, {:page, :up, rows}} when is_integer(at) -> pick(todos, at - max(rows, 1) + 1)
      _ -> move(uuid, todos, direction)
    end
  end

  @doc """
  Where `j` (`:down`) or `k` (`:up`) lands for a cursor a write re-sorted
  within the list, given the snapshot's `moved_from`, `{uuid, above, below}`:
  the row that followed its old place, or the one that preceded it, as if it
  had not moved (list spec §4, T-161). `nil` when that does not apply (another
  cursor, another move, or a neighbour no longer drawn): step as `move/4`
  does, from the row's new place.
  """
  @spec moved_step(binary() | nil, [todo()], direction(), tuple() | nil) :: binary() | nil
  def moved_step(uuid, todos, direction, {uuid, above, below})
      when is_binary(uuid) and direction in [:down, :up] do
    target = if direction == :down, do: below, else: above
    if is_binary(target) and index_of(todos, target) != nil, do: target
  end

  def moved_step(_uuid, _todos, _direction, _moved_from), do: nil

  defp pick(todos, index), do: Enum.at(todos, clamp(index, length(todos))).uuid

  @doc """
  The drawn row an undrawn `uuid` sits under, for `move/4`: its nearest
  drawn ancestor in the tree `rows`, when that row is shut over it (a
  collapsed caret, or the "N more levels" depth cap). `nil` for a drawn
  cursor, or for one a query hides under an open row: that has no place in
  the list and keeps B-123's step onto the first row.
  """
  @spec hidden_under(binary() | nil, [map()], [todo()]) :: binary() | nil
  def hidden_under(uuid, rows, all) when is_binary(uuid) do
    drawn = for %{loop?: false} = row <- rows, into: %{}, do: {row.uuid, row}

    with false <- Map.has_key?(drawn, uuid),
         up when is_binary(up) <- Enum.find(TodoMe.Core.Subtasks.ancestors(all, uuid), &drawn[&1]),
         true <- drawn[up].caret == :collapsed or Map.get(drawn[up], :more_levels, 0) > 0 do
      up
    else
      _ -> nil
    end
  end

  def hidden_under(_uuid, _rows, _all), do: nil

  # A cursor that isn't in the list (a TODO opened from a parent's subtask
  # rows while the filter hides it) steps onto the first row, as a nil one
  # does; stepping from row zero skipped it (QA B-056).
  defp step(uuid, todos, delta) do
    case index_of(todos, uuid) do
      nil -> hd(todos).uuid
      index -> Enum.at(todos, clamp(index + delta, length(todos))).uuid
    end
  end

  defp resolve_or(uuid, todos, index_fun) do
    index = index_of(todos, uuid) || 0
    Enum.at(todos, clamp(index_fun.(index), length(todos))).uuid
  end

  @doc """
  Moves the cursor around a board.

  `:up`/`:down` walk the current column; `:left`/`:right` change column,
  keeping the same row where the neighbouring column is long enough and
  landing on its last card otherwise. Empty columns are skipped, because
  stopping on a column with nothing to point at would strand the cursor.
  """
  @spec move_board(uuid :: binary() | nil, board(), direction()) :: binary() | nil
  def move_board(uuid, board, direction) do
    columns = Enum.map(board, fn {_key, _title, todos} -> todos end)

    case locate(columns, uuid) do
      nil -> start_uuid(columns, direction)
      {col, row} -> board_step(columns, col, row, direction)
    end
  end

  # With no cursor the first non-empty column is the current one, so End
  # goes to its last card, as it does in the list (QA B-236, B-163).
  defp start_uuid(columns, :last) do
    case Enum.find(columns, &(&1 != [])) do
      nil -> nil
      column -> List.last(column).uuid
    end
  end

  defp start_uuid(columns, _direction), do: first_uuid(columns)

  defp board_step(columns, col, row, direction) when direction in [:left, :right] do
    delta = if direction == :left, do: -1, else: 1

    case next_non_empty(columns, col + delta, delta) do
      nil -> Enum.at(columns, col) |> Enum.at(row) |> uuid_of()
      target -> Enum.at(columns, target) |> at_clamped(row) |> uuid_of()
    end
  end

  defp board_step(columns, col, row, direction) do
    column = Enum.at(columns, col)

    delta =
      case direction do
        :up -> -1
        :down -> 1
        :first -> -length(column)
        :last -> length(column)
        {:page, :up, rows} -> -max(rows, 1)
        {:page, :down, rows} -> max(rows, 1)
      end

    column |> at_clamped(row + delta) |> uuid_of()
  end

  @doc """
  The board column key a uuid currently sits in, or `nil`.

  Used by the `<`/`>` bindings, which change a TODO's status by naming the
  adjacent column rather than by knowing the status vocabulary.
  """
  @spec column_of(uuid :: binary() | nil, board()) :: atom() | nil
  def column_of(nil, _board), do: nil

  def column_of(uuid, board) do
    Enum.find_value(board, fn {key, _title, todos} ->
      if Enum.any?(todos, &(&1.uuid == uuid)), do: key
    end)
  end

  @doc """
  The column key `steps` away from a uuid's current column, clamped.

  Returns `nil` when the cursor is not on the board or cannot move further,
  so the caller writes nothing rather than writing the same status again.

  A TODO drawn in Blocked only because it waits on a blocker steps from its
  own status's column, so `>` on a waiting In-progress TODO is Blocked, not
  Done (QA B-285).
  """
  @spec adjacent_column(uuid :: binary() | nil, board(), -1 | 1) :: atom() | nil
  def adjacent_column(uuid, board, steps) when steps in [-1, 1] do
    keys = Enum.map(board, fn {key, _title, _todos} -> key end)

    with key when not is_nil(key) <- column_of(uuid, board),
         key = stepping_column(key, uuid, board),
         index when not is_nil(index) <- index_of_key(keys, key),
         target when target >= 0 and target < length(keys) <- index + steps do
      Enum.at(keys, target)
    else
      _out_of_range -> nil
    end
  end

  @doc "The 0-based row of `uuid` in `todos`, or `nil`."
  @spec index_of([todo()], binary() | nil) :: non_neg_integer() | nil
  def index_of(_todos, nil), do: nil

  def index_of(todos, uuid) do
    Enum.find_index(todos, &(&1.uuid == uuid))
  end

  defp index_of_key(keys, key), do: Enum.find_index(keys, &(&1 == key))

  defp stepping_column(:blocked, uuid, board) do
    {:blocked, _title, todos} = List.keyfind(board, :blocked, 0)
    todos |> Enum.find(&(&1.uuid == uuid)) |> Kanban.status_column()
  end

  defp stepping_column(key, _uuid, _board), do: key

  defp locate(columns, uuid) do
    columns
    |> Enum.with_index()
    |> Enum.find_value(fn {todos, col} ->
      case index_of(todos, uuid) do
        nil -> nil
        row -> {col, row}
      end
    end)
  end

  defp next_non_empty(columns, index, delta) do
    cond do
      index < 0 or index >= length(columns) -> nil
      Enum.at(columns, index) == [] -> next_non_empty(columns, index + delta, delta)
      true -> index
    end
  end

  defp first_uuid(columns) do
    columns
    |> Enum.find(&(&1 != []))
    |> case do
      nil -> nil
      [first | _] -> first.uuid
    end
  end

  defp at_clamped([], _index), do: nil
  defp at_clamped(todos, index), do: Enum.at(todos, clamp(index, length(todos)))

  defp uuid_of(nil), do: nil
  defp uuid_of(%Memelex.TidBit{uuid: uuid}), do: uuid

  defp clamp(index, length) when length > 0, do: index |> max(0) |> min(length - 1)
  defp clamp(_index, _length), do: 0
end
