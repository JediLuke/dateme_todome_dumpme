defmodule TodoMe.Core.Subtasks do
  @moduledoc """
  The pure half of subtasks: reading parent/child relationships.

  A subtask relationship is a typed link child → parent with
  `kind: "subtask_of"`, and nothing else (the user's "Typed link only",
  QA INBOX U-008). `TodoStore` holds the whole collection in memory, so
  children-of-X is one scan, the same shape as the board grouping.

  A TODO has one parent: if stored data somehow carries two `subtask_of`
  links, the oldest (`created`) wins.

  `meta["parent_uuid"]`, the spelling TodoMe wrote before, is read only by
  `link_migration/1`, which gives those older children their link at boot.
  """

  alias TodoMe.Core.Similar

  @parent_kind "subtask_of"

  @doc "The parent's uuid, or nil — a TODO is a subtask iff this is set."
  def parent_uuid(%Memelex.TidBit{} = tidbit) do
    case parent_links(tidbit) do
      [oldest | _rest] -> oldest.uuid
      [] -> nil
    end
  end

  @doc "A TODO's `subtask_of` links, oldest first."
  def parent_links(%Memelex.TidBit{links: links}) do
    (links || [])
    |> Enum.filter(&(is_map(&1) and to_string(Map.get(&1, :kind)) == @parent_kind))
    |> Enum.sort_by(&{is_nil(&1[:created]), to_string(&1[:created])})
  end

  @migrated_key "subtask_link_migrated"

  @doc """
  The B-076 migration's plan: which older subtasks, recorded only as
  `meta["parent_uuid"]`, get a `subtask_of` link.

  Returns `{to_link, orphans}`. `to_link` pairs each such TODO with its
  parent's uuid. A TODO is left out when it already has a `subtask_of` link
  or carries the `"#{@migrated_key}"` marker (so a child detached after the
  migration is never re-attached). `orphans` name a parent that is missing,
  deleted or the TODO itself; they are left alone and show as top-level.
  An untyped link to the parent doesn't count: it is kept, and the typed one
  is added beside it.
  """
  def link_migration(all) do
    live = for t <- all, not Map.get(t, :deleted?, false), into: MapSet.new(), do: t.uuid

    {to_link, orphans} =
      all
      |> Enum.filter(&needs_link?/1)
      |> Enum.split_with(fn t ->
        parent = meta_value(t.meta, "parent_uuid")
        parent != t.uuid and MapSet.member?(live, parent)
      end)

    {Enum.map(to_link, &{&1, meta_value(&1.meta, "parent_uuid")}), orphans}
  end

  @doc "The meta key that marks a TODO the B-076 migration has handled."
  def migrated_key, do: @migrated_key

  defp needs_link?(tidbit) do
    is_binary(meta_value(tidbit.meta, "parent_uuid")) and parent_links(tidbit) == [] and
      is_nil(meta_value(tidbit.meta, @migrated_key))
  end

  @doc "Every TODO whose parent is `uuid`, in the order given."
  def children(all, uuid) when is_binary(uuid) do
    Enum.filter(all, &(parent_uuid(&1) == uuid))
  end

  @doc """
  Every TODO below `uuid`, at any depth, each one before its own parent.

  That order is the order to write in (QA B-076 piece 3): completing or
  deleting a subtree child-first means a failure midway leaves the parent
  as it was. Each TODO is visited once, so a cycle already in stored data
  ends the walk instead of looping.
  """
  def descendants(all, uuid) when is_binary(uuid) do
    {found, _seen} = walk_down(all, uuid, MapSet.new([uuid]))
    found
  end

  @doc "The descendants that are still open: neither done nor cancelled."
  def open_descendants(all, uuid) do
    Enum.reject(descendants(all, uuid), &(&1.status in ["done", "cancelled"]))
  end

  defp walk_down(all, uuid, seen) do
    all
    |> children(uuid)
    |> Enum.reduce({[], seen}, fn child, {found, seen} ->
      if MapSet.member?(seen, child.uuid) do
        {found, seen}
      else
        {below, seen} = walk_down(all, child.uuid, MapSet.put(seen, child.uuid))
        {found ++ below ++ [child], seen}
      end
    end)
  end

  @doc """
  The uuids of `uuid`'s parent, its parent's parent and so on, nearest
  first, ending at a TODO with no parent or a parent that isn't in `all`.
  Each TODO is named once, so a cycle already in stored data ends the walk
  (QA B-165: a new subtask opens every row above it).
  """
  def ancestors(all, uuid) when is_binary(uuid) do
    by_uuid = Map.new(all, &{&1.uuid, &1})
    climb(by_uuid, uuid, [], MapSet.new([uuid]))
  end

  defp climb(by_uuid, uuid, found, seen) do
    with %{} = tidbit <- Map.get(by_uuid, uuid),
         up when is_binary(up) <- parent_uuid(tidbit),
         true <- Map.has_key?(by_uuid, up) and not MapSet.member?(seen, up) do
      climb(by_uuid, up, [up | found], MapSet.put(seen, up))
    else
      _top -> Enum.reverse(found)
    end
  end

  @doc """
  The TODOs `uuid` could be made a subtask of, matched by title against
  `draft` for the "Make a subtask of…" picker (QA B-076 piece 4b). The
  matching is `Core.Similar`'s, so a draft under three characters matches
  nothing.

  Never the TODO itself, anything below it (that would loop), the parent it
  already has, or a deleted TODO. Open TODOs come first, then done and
  cancelled ones, each in `Similar`'s closest-first order; at most `:limit`
  (default 5).

  A nil `uuid` is a TODO not made yet, the New TODO dialog's draft (Q-025
  piece b): nothing is below it, and the parent it already names, if any,
  comes in as `:parent`.
  """
  def parent_candidates(all, uuid, draft, opts \\ [])

  def parent_candidates(all, nil, draft, opts),
    do: candidates_outside(all, MapSet.new([Keyword.get(opts, :parent)]), draft, opts)

  def parent_candidates(all, uuid, draft, opts) when is_binary(uuid) do
    current = Enum.find(all, &(&1.uuid == uuid))
    below = for t <- descendants(all, uuid), into: MapSet.new(), do: t.uuid
    shut = MapSet.union(below, MapSet.new([uuid, current && parent_uuid(current)]))
    candidates_outside(all, shut, draft, opts)
  end

  defp candidates_outside(all, shut, draft, opts) do
    candidates =
      Enum.reject(all, &(MapSet.member?(shut, &1.uuid) or Map.get(&1, :deleted?, false)))

    draft
    |> Similar.picker_titles(candidates, limit: length(candidates), open_first: true)
    |> Enum.take(Keyword.get(opts, :limit, 5))
  end

  @doc "The set of uuids that have at least one child."
  def parent_uuids(all) do
    all
    |> Enum.map(&parent_uuid/1)
    |> Enum.reject(&is_nil/1)
    |> MapSet.new()
  end

  @doc """
  `progress/2` for every TODO at once: a map from a parent's uuid to its
  `{done, total}`, holding only the parents that have a pill.

  One pass over `all`, where calling `progress/2` per card is one pass per
  card: the board drew every card that way on every pointer move of a drag,
  and at 300 cards that was the trail (T-76).
  """
  def progress_by_parent(all) do
    all
    |> Enum.reject(&(&1.status == "cancelled"))
    |> Enum.reduce(%{}, fn todo, acc ->
      case parent_uuid(todo) do
        nil ->
          acc

        parent ->
          done = if todo.status == "done", do: 1, else: 0
          Map.update(acc, parent, {done, 1}, fn {d, n} -> {d + done, n + 1} end)
      end
    end)
  end

  @doc """
  `{done, total}` across `uuid`'s children, or nil when it has none.

  A cancelled child is no work left, so it is left out of both: once the
  others are done the pill reads "2 of 2", and a parent whose children are
  all cancelled has no pill (QA Q-029).
  """
  def progress(all, uuid) do
    case Enum.reject(children(all, uuid), &(&1.status == "cancelled")) do
      [] ->
        nil

      kids ->
        {Enum.count(kids, &(&1.status == "done")), length(kids)}
    end
  end

  @doc """
  Whether making `child_uuid` a subtask of `parent_uuid` would loop.

  Walks parent links upward through the collection; a TODO cannot parent
  itself or any of its ancestors. Bounded by the collection size, so a
  cycle already present in stored data cannot hang the check.
  """
  def would_cycle?(all, child_uuid, parent_uuid) do
    child_uuid == parent_uuid or ancestor?(all, parent_uuid, child_uuid, length(all))
  end

  defp ancestor?(_all, _current, _target, 0), do: true

  defp ancestor?(all, current, target, budget) do
    case Enum.find(all, &(&1.uuid == current)) do
      nil ->
        false

      tidbit ->
        case parent_uuid(tidbit) do
          nil -> false
          ^target -> true
          next -> ancestor?(all, next, target, budget - 1)
        end
    end
  end

  defp meta_value([meta | _rest], key) when is_map(meta), do: Map.get(meta, key)
  defp meta_value(meta, key) when is_map(meta), do: Map.get(meta, key)
  defp meta_value(_meta, _key), do: nil
end
