defmodule TodoMe.Memex.TODOs do
  @moduledoc """
  TodoMe's guarded read/write facade over Memelex.

  This is the only application module, alongside `TodoMe.Memex.Boot`, that
  calls Memelex application APIs.

  Three rules hold here:

  * **Canonical setters.** Writes go through `Memelex.My.TODOs` /
    `Memelex.My.Wiki.update/2`, never by hand-building a `%TidBit{}` and
    saving it. Memelex owns tag rules, history and the `:tidbit_saved` event;
    reaching around it makes every other memex client's view of a TODO wrong.
    Where a canonical setter cannot express the write, the reason is recorded
    in `DEVIATIONS.md` and the fallback is still `Wiki.update/2` — a
    `merge_meta` modification — rather than a raw save.
  * **Nothing raises at the boundary.** Every read and write returns
    `{:ok, value}` or `{:error, message}`. A RadixCache store is a long-lived
    process holding the retained snapshot; one malformed TidBit in a real
    memex must show up as an error message in the UI, not as a crash loop.
  * **One write per user action.** Creation is a single `new/1` carrying
    title, body, meta and status together, so one `:tidbit_saved` event and
    one store refresh follow.

  Status is canonical on `tidbit.status` and persisted by Memelex itself
  (`tidbits.status`, migration 20260816000001). `nil` means untriaged; the
  vocabulary is `TodoMe.Core.Status`. TodoMe owns no tables.
  """

  require Logger

  @statuses TodoMe.Core.Status.all()

  @doc """
  Every `#TODO` TidBit.

  Returns `{:error, message}` rather than raising: `Memelex.My.TODOs.all/0`
  walks user data, and some of its filters raise on unexpected date shapes.
  """
  @spec fetch_all() :: {:ok, [%Memelex.TidBit{}]} | {:error, String.t()}
  def fetch_all do
    safely(fn -> {:ok, Enum.map(Memelex.My.TODOs.all(), &readable/1)} end)
  end

  @spec get(binary()) :: {:ok, %Memelex.TidBit{}} | {:error, String.t()}
  def get(uuid) when is_binary(uuid) do
    safely(fn -> {:ok, readable(Memelex.My.Wiki.get!(%{uuid: uuid}))} end)
  end

  # Memelex refuses to write bytes that aren't UTF-8, but a program writing
  # the sqlite file directly can leave them, and the list pane died
  # measuring such a title, again on every restart (QA B-446).
  defp readable(%Memelex.TidBit{} = tidbit) do
    %{
      tidbit
      | title: utf8(tidbit.title),
        data: utf8(tidbit.data),
        tags: utf8(tidbit.tags),
        history: utf8(tidbit.history)
    }
  end

  defp readable(other), do: other

  defp utf8(text) when is_binary(text), do: TodoMe.Core.Validate.valid_utf8(text)
  defp utf8(list) when is_list(list), do: Enum.map(list, &utf8/1)
  defp utf8(%{log: log} = entry) when is_binary(log), do: %{entry | log: utf8(log)}
  defp utf8(other), do: other

  @doc """
  The uuids, of those given, that name no live tidbit: soft-deleted, or
  not in the memex at all (QA B-261). `fetch_all/0` leaves deleted TODOs
  out, so without this a description link to one can't be told from a
  link to some other memex note.
  """
  @spec gone([binary()]) :: MapSet.t(binary())
  def gone(uuids) do
    for uuid <- Enum.uniq(uuids), not live?(uuid), into: MapSet.new(), do: uuid
  end

  # An older tidbit may carry `deleted?: nil`: only `true` is deleted.
  defp live?(uuid) do
    case get(uuid) do
      {:ok, %Memelex.TidBit{deleted?: true}} -> false
      {:ok, %Memelex.TidBit{}} -> true
      _not_found -> false
    end
  end

  # A TODO read for a write. Another program (Luke's standalone TodoMe, the
  # Story River, any memex client) can soft-delete it with no event, so the
  # list still shows it; every Todos-view gesture then wrote into the deleted
  # row without a word and the TODO vanished (Merlinex M-341, F-261). The
  # details editor's Save already refuses in the same words (M-338).
  defp live(uuid) do
    case get(uuid) do
      {:ok, %Memelex.TidBit{deleted?: true, title: title}} ->
        {:error, ~s("#{title || "Untitled"}" was deleted elsewhere)}

      found_or_error ->
        found_or_error
    end
  end

  # A new subtask's parent, deleted elsewhere: the child would be a live
  # TODO linked under a deleted one, listed at the top level (F-261).
  defp live_parent(%{parent_uuid: parent}) when is_binary(parent) do
    with {:ok, _parent} <- live(parent), do: :ok
  end

  defp live_parent(_top_level), do: :ok

  @doc """
  Creates a TODO from a form map in one write.

  `Memelex.My.TODOs.new/1` accepts `meta:` and `status:` alongside the title
  and body and returns the saved TidBit, so priority, dates and status all
  land in the same row — one storage write and one `:tidbit_saved` event.
  """
  def create(%{title: title} = form) when is_binary(title) do
    with :ok <- live_parent(form), do: create_checked(form, title)
  end

  defp create_checked(form, title) do
    safely(fn ->
      params =
        %{title: TodoMe.Core.Validate.title(title), data: Map.get(form, :description) || ""}
        |> put_new_meta(form)
        |> put_new_status(form)
        |> put_new_tags(form)
        |> put_new_parent_link(form)

      {:ok, Memelex.My.TODOs.new(params)}
    end)
    |> also_log([created_log(form)])
    |> also_sync_links()
  end

  @doc """
  B-076's migration: gives each older subtask, recorded only as
  `meta["parent_uuid"]`, the `subtask_of` link TodoMe now reads.

  It only adds (the user's condition, QA INBOX U-008). Each migrated TODO
  gets one save adding the link and a `"subtask_link_migrated"` meta marker
  (an ISO timestamp); `meta["parent_uuid"]` and any untyped link to the
  parent stay where they are. The marker makes a second run a no-op even for
  a child detached since. A TODO whose parent is missing or deleted is left
  untouched and logged. Returns `{:ok, migrated_count}`.
  """
  def migrate_subtask_links do
    with {:ok, all} <- fetch_all() do
      {to_link, orphans} = TodoMe.Core.Subtasks.link_migration(all)
      stamp = DateTime.utc_now() |> DateTime.to_iso8601()
      migrated = Enum.count(to_link, &match?({:ok, _}, add_parent_link(&1, stamp)))

      for orphan <- orphans do
        Logger.warning(
          "TodoMe: subtask #{orphan.uuid} names a parent that is missing or deleted; left top-level"
        )
      end

      if to_link != [] or orphans != [] do
        Logger.info(
          "TodoMe: subtask link migration linked #{migrated} of #{length(to_link)} " <>
            "(#{length(orphans)} orphaned)"
        )
      end

      {:ok, migrated}
    end
  end

  # One save: the marker is merged in memory, then the link update writes both.
  defp add_parent_link({child, parent_uuid}, stamp) do
    link = %{uuid: parent_uuid, kind: "subtask_of"}

    safely(fn ->
      child
      |> Memelex.TidBit.modify(%{merge_meta: %{TodoMe.Core.Subtasks.migrated_key() => stamp}})
      |> Memelex.TidBit.modify(%{append_to_history: "Made a subtask (link migration)"})
      |> Memelex.My.Wiki.update(%{links: (child.links || []) ++ [link]})
    end)
  end

  def set_status(uuid, status) when is_binary(uuid) and (is_nil(status) or status in @statuses) do
    with {:ok, tidbit} <- live(uuid) do
      safely(fn -> write_status(tidbit, status) end)
      |> also_log([status_log(tidbit.status, status)])
    end
  end

  def set_priority(uuid, priority)
      when is_binary(uuid) and (is_nil(priority) or (is_integer(priority) and priority >= 1)) do
    with {:ok, tidbit} <- live(uuid) do
      safely(fn -> write_priority(tidbit, priority) end)
      |> also_log([priority_log(tidbit, priority)])
    end
  end

  def set_due_date(uuid, date) when is_binary(uuid) and (is_nil(date) or is_struct(date, Date)) do
    set_date(uuid, "due_date", date)
  end

  def set_planned_date(uuid, date)
      when is_binary(uuid) and (is_nil(date) or is_struct(date, Date)) do
    set_date(uuid, "planned_date", date)
  end

  defp set_date(uuid, key, date) do
    with {:ok, before} <- live(uuid) do
      stale = stale_date_tag(before, key, date)
      # Untag before tagging: each write is applied to the struct it is given.
      uuid
      |> merge_meta(%{key => date})
      |> drop_date_tag(stale)
      |> also_date_tag(date)
      |> also_log([date_log(before, key, date)])
    end
  end

  # The constellation's date system is deliberately loose: dates live in meta
  # (TodoMe's spelling) AND as ISO-8601 tags (the spelling
  # `Memelex.My.Calendar` reads). Neither is canonical; every producer applies
  # every spelling it can, every consumer reads them all. This is the producer
  # half — best-effort, so a tag failure never fails the meta write that
  # already happened. A change or clear untags the old day through the
  # canonical `remove_tags`, unless the TODO's other date is still on it (the
  # user's call, QA Q-010; a hand-added tag on that day goes too).
  defp also_date_tag({:ok, tidbit} = result, %Date{} = date) do
    safely(fn -> Memelex.My.Wiki.tag(tidbit, Date.to_iso8601(date)) end)
    result
  end

  defp also_date_tag(result, _date), do: result

  defp stale_date_tag(tidbit, key, date) do
    {old, other} =
      case key do
        "due_date" -> {due_day(tidbit), planned_day(tidbit)}
        "planned_date" -> {planned_day(tidbit), due_day(tidbit)}
      end

    if old in [nil, other, date && Date.to_iso8601(date)], do: nil, else: old
  end

  defp due_day(tidbit), do: TodoMe.Core.Dates.due_date_string(tidbit)
  defp planned_day(tidbit), do: TodoMe.Core.Dates.planned_date_string(tidbit)

  defp drop_date_tag({:ok, tidbit}, day) when is_binary(day) do
    case safely(fn -> Memelex.My.Wiki.update(tidbit, %{remove_tags: [day]}) end) do
      {:ok, _untagged} = result -> result
      _failed -> {:ok, tidbit}
    end
  end

  defp drop_date_tag(result, _day), do: result

  def set_description(uuid, text) when is_binary(uuid) and is_binary(text) do
    with {:ok, tidbit} <- live(uuid) do
      safely(fn -> {:ok, Memelex.My.TODOs.set_description(tidbit, text)} end)
      |> also_log([description_log(tidbit, text)])
      |> also_sync_links()
    end
  end

  @doc """
  Applies a full record edit (the details editor's Save).

  Each field is written with its own canonical modification and only when the
  caller supplied it, so an editor that never touched the due date cannot
  clear one, and a validation failure leaves the record untouched.
  """
  def update_details(uuid, attrs) when is_binary(uuid) and is_map(attrs) do
    with :ok <- validate_details(attrs),
         {:ok, tidbit} <- live(uuid) do
      safely(fn ->
        tidbit
        |> apply_title(Map.get(attrs, :title, :unchanged))
        |> then_apply(&apply_description(&1, Map.get(attrs, :description, :unchanged)))
        |> then_apply(&apply_meta(&1, attrs))
        |> then_apply(&apply_status(&1, Map.get(attrs, :status, :unchanged)))
        |> then_apply(&apply_tags(&1, Map.get(attrs, :tags, :unchanged)))
      end)
      |> also_log(details_logs(tidbit, attrs))
      |> also_sync_links(Map.has_key?(attrs, :description))
    end
  end

  def mark_complete(uuid) when is_binary(uuid), do: set_status(uuid, "done")

  @doc """
  Soft-deletes a TODO (Memelex sets `deleted?`/`deleted_at`).

  The record survives, so the delete is logged too: after it, on a fresh read
  that carries `deleted?`, so the log's save cannot undelete it.
  """
  def delete(uuid) when is_binary(uuid) do
    with {:ok, tidbit} <- get(uuid) do
      safely(fn ->
        case Memelex.My.Wiki.delete(tidbit) do
          {:ok, _deleted_row} -> {:ok, tidbit}
          :ok -> {:ok, tidbit}
          {:error, reason} -> {:error, format_reason(reason)}
        end
      end)
      |> also_log(["Deleted"])
    end
  end

  @doc """
  Makes `uuid` a subtask of `parent_uuid`, or top-level when it is nil.

  One save replaces only the `subtask_of` links, keeping every other link,
  and the same save's history line names the old parent by title and uuid,
  so the link it drops is still on record (QA B-076, the user's "ensure we
  dont delete anything"). Refuses a parent that would make a loop.
  """
  def set_parent(uuid, parent_uuid)
      when is_binary(uuid) and (is_nil(parent_uuid) or is_binary(parent_uuid)) do
    with {:ok, tidbit} <- live(uuid),
         {:ok, all} <- fetch_all(),
         :ok <- refuse_cycle(all, uuid, parent_uuid) do
      old = TodoMe.Core.Subtasks.parent_uuid(tidbit)

      if old == parent_uuid do
        {:ok, tidbit}
      else
        kept = Enum.reject(tidbit.links || [], &(to_string(Map.get(&1, :kind)) == "subtask_of"))
        new = if parent_uuid, do: [%{uuid: parent_uuid, kind: "subtask_of"}], else: []
        line = "Parent: #{named_label(all, old)} → #{named_label(all, parent_uuid)}"

        safely(fn ->
          tidbit
          |> Memelex.TidBit.modify(%{append_to_history: line})
          |> Memelex.My.Wiki.update(%{links: kept ++ new})
        end)
      end
    end
  end

  @doc """
  Makes `uuid` wait on `blocker_uuid` (QA INBOX U-011, B-275 piece 2).

  One save adds a `blocked_by` link and keeps every other link, with a
  history line naming the blocker. A link already there writes nothing.
  Refuses the TODO itself, a TODO that isn't live, and a link that would
  close a loop.
  """
  def add_blocker(uuid, blocker_uuid) when is_binary(uuid) and is_binary(blocker_uuid) do
    with {:ok, tidbit} <- live(uuid),
         {:ok, all} <- fetch_all(),
         :ok <- refuse_loop(all, tidbit, blocker_uuid) do
      if blocker_uuid in TodoMe.Core.Blockers.blocker_uuids(tidbit) do
        {:ok, tidbit}
      else
        link = %{uuid: blocker_uuid, kind: TodoMe.Core.Blockers.kind()}

        safely(fn ->
          tidbit
          |> Memelex.TidBit.modify(%{
            append_to_history: "Blocked by: + #{parent_label(all, blocker_uuid)}"
          })
          |> Memelex.My.Wiki.update(%{links: (tidbit.links || []) ++ [link]})
        end)
      end
    end
  end

  @doc """
  Stops `uuid` waiting on `blocker_uuid`: one save drops that blocker's
  `blocked_by` links and keeps every other link, with a history line naming
  it. No such link writes nothing.
  """
  def remove_blocker(uuid, blocker_uuid) when is_binary(uuid) and is_binary(blocker_uuid) do
    with {:ok, tidbit} <- live(uuid),
         {:ok, all} <- fetch_all() do
      case Enum.split_with(tidbit.links || [], &blocked_by?(&1, blocker_uuid)) do
        {[], _kept} ->
          {:ok, tidbit}

        {_gone, kept} ->
          safely(fn ->
            tidbit
            |> Memelex.TidBit.modify(%{
              append_to_history: "Blocked by: − #{named_label(all, blocker_uuid)}"
            })
            |> Memelex.My.Wiki.update(%{links: kept})
          end)
      end
    end
  end

  # A deleted TODO is out of `all`, but its tidbit keeps its title, so a line
  # about it still names it: a removed blocker (QA B-275 piece 3a: the pane's
  # "(deleted TODO)" ×), or the parent another client deleted (QA B-379).
  defp named_label(all, nil), do: parent_label(all, nil)

  defp named_label(all, uuid) do
    with nil <- Enum.find(all, &(&1.uuid == uuid)),
         {:ok, %Memelex.TidBit{} = gone} <- get(uuid) do
      parent_label([gone], uuid)
    else
      _live_or_missing -> parent_label(all, uuid)
    end
  end

  defp blocked_by?(link, uuid) do
    is_map(link) and Map.get(link, :uuid) == uuid and
      to_string(Map.get(link, :kind)) == TodoMe.Core.Blockers.kind()
  end

  defp refuse_loop(all, tidbit, blocker_uuid) do
    blocker = Enum.find(all, &(&1.uuid == blocker_uuid))

    cond do
      blocker_uuid == tidbit.uuid ->
        {:error, "A TODO can't wait on itself"}

      is_nil(blocker) ->
        {:error, "No such TODO to wait on"}

      TodoMe.Core.Blockers.would_loop?(all, tidbit.uuid, blocker_uuid) ->
        {:error, ~s(Would make a loop: "#{blocker.title}" already waits on "#{tidbit.title}")}

      true ->
        :ok
    end
  end

  defp refuse_cycle(_all, _uuid, nil), do: :ok

  defp refuse_cycle(all, uuid, parent_uuid) do
    if TodoMe.Core.Subtasks.would_cycle?(all, uuid, parent_uuid),
      do: {:error, "A TODO cannot be a subtask of itself or of its own subtasks"},
      else: :ok
  end

  defp parent_label(_all, nil), do: "top level"

  defp parent_label(all, uuid) do
    case Enum.find(all, &(&1.uuid == uuid)) do
      %{title: title} when is_binary(title) -> "\"#{title}\" (#{uuid})"
      _unknown -> uuid
    end
  end

  # ── writes ────────────────────────────────────────────────────────────────

  defp write_status(%Memelex.TidBit{status: status} = tidbit, status), do: {:ok, tidbit}

  defp write_status(tidbit, nil) do
    # `My.TODOs.set_status/2` guards against nil; clearing back to untriaged
    # still goes through the canonical modify path.
    Memelex.My.Wiki.update(tidbit, %{"status" => nil})
  end

  defp write_status(tidbit, status) when status in @statuses do
    {:ok, Memelex.My.TODOs.set_status(tidbit, status)}
  end

  defp write_priority(tidbit, priority) when is_integer(priority) do
    {:ok, Memelex.My.TODOs.set_priority(tidbit, priority)}
  end

  defp write_priority(tidbit, nil) do
    # There is no canonical "unset priority"; merge_meta is the canonical
    # modification that expresses it. A nil meta value reads back as absent
    # (`TodoMe.Core.Dates` and `Memelex.TidBit.priority/1` both treat it so).
    Memelex.My.Wiki.update(tidbit, %{merge_meta: %{"priority" => nil}})
  end

  defp merge_meta(uuid, meta) when is_map(meta) do
    with {:ok, tidbit} <- get(uuid) do
      safely(fn -> Memelex.My.Wiki.update(tidbit, %{merge_meta: meta}) end)
    end
  end

  defp apply_title(tidbit, :unchanged), do: {:ok, tidbit}

  defp apply_title(tidbit, title) do
    trimmed = TodoMe.Core.Validate.title(title)

    if trimmed == tidbit.title,
      do: {:ok, tidbit},
      else: Memelex.My.Wiki.update(tidbit, %{title: trimmed})
  end

  defp apply_description(tidbit, :unchanged), do: {:ok, tidbit}
  defp apply_description(%{data: text} = tidbit, text), do: {:ok, tidbit}

  defp apply_description(tidbit, text) do
    {:ok, Memelex.My.TODOs.set_description(tidbit, text)}
  end

  defp apply_meta(tidbit, attrs) do
    meta =
      %{}
      |> put_meta_key("priority", Map.get(attrs, :priority, :unchanged))
      |> put_meta_key("due_date", Map.get(attrs, :due_date, :unchanged))
      |> put_meta_key("planned_date", Map.get(attrs, :planned_date, :unchanged))

    if meta == %{} do
      {:ok, tidbit}
    else
      Memelex.My.Wiki.update(tidbit, %{merge_meta: meta})
    end
  end

  defp apply_status(tidbit, :unchanged), do: {:ok, tidbit}
  defp apply_status(tidbit, status), do: write_status(tidbit, status)

  # `:tags` is the editor's whole chip set: the labels and every ISO day
  # (QA Q-028). Only `#TODO` is kept as it is.
  defp apply_tags(tidbit, :unchanged), do: {:ok, tidbit}

  defp apply_tags(tidbit, labels) do
    tags = TodoMe.Core.Tags.replace_editor_tags(tidbit.tags, labels)

    if tags == tidbit.tags,
      do: {:ok, tidbit},
      else: Memelex.My.Wiki.update(tidbit, %{replace_tags: tags})
  end

  # Chains canonical modifications, each of which returns {:ok, tidbit}, so a
  # failure part-way through stops rather than writing the rest.
  defp then_apply({:ok, tidbit}, fun), do: fun.(tidbit)
  defp then_apply({:error, _reason} = error, _fun), do: error

  # ── history (QA B-048, the user's answer to Q-011) ───────────────────────

  # Every write TodoMe makes is recorded through the canonical
  # `My.TODOs.log/2`, once the write has succeeded. Memelex appends history
  # only when asked (`merge_meta`, `title` and `"status"` record nothing), so
  # without this the details pane's timeline stays empty. History is
  # append-only: nothing here edits or removes an entry. Each line is logged on
  # a fresh read, because a write chain may hand back a struct an earlier step
  # has since saved over (`also_date_tag/2` returns the untagged one), and
  # `log/2` saves the whole struct. Best-effort, like the date tags: a failed
  # log never fails the write that already happened. If Memelex ever records
  # history inside `TidBit.modify/2` itself, these calls must go, or every
  # entry is doubled.
  defp also_log({:ok, %Memelex.TidBit{uuid: uuid}} = result, lines) do
    case Enum.reject(lines, &is_nil/1) do
      [] ->
        result

      lines ->
        Enum.reduce_while(lines, result, fn line, acc ->
          logged =
            with {:ok, fresh} <- get(uuid) do
              safely(fn -> {:ok, Memelex.My.TODOs.log(fresh, line)} end)
            end

          case logged do
            {:ok, %Memelex.TidBit{}} -> {:cont, logged}
            _failed -> {:halt, acc}
          end
        end)
    end
  end

  defp also_log(result, _lines), do: result

  # QA B-075 (INBOX U-007): the memex:// links in a description become
  # `mentions` links. Run after every description write, links or not, so
  # editing the last link out clears its mention. `sync_links/1` saves on
  # its own, so it gets a fresh read taken after the history lines, and the
  # TODO is read again with its mentions. A failed sync keeps the write:
  # the description is saved, only the mention is missing, and it is logged.
  defp also_sync_links(result, description_written? \\ true)

  defp also_sync_links({:ok, %Memelex.TidBit{uuid: uuid}} = result, true) do
    with {:ok, fresh} <- get(uuid),
         {:ok, :ok} <- safely(fn -> {:ok, Memelex.My.Wiki.sync_links(fresh)} end),
         {:ok, synced} <- get(uuid) do
      {:ok, synced}
    else
      failed ->
        Logger.warning("TodoMe: could not sync the links of #{uuid}: #{inspect(failed)}")
        result
    end
  end

  defp also_sync_links(result, _description_written?), do: result

  defp created_log(%{parent_uuid: parent}) when is_binary(parent), do: "Created as a subtask"
  defp created_log(_form), do: "Created"

  defp status_log(same, same), do: nil

  defp status_log(old, new) do
    "Status: #{TodoMe.Core.Status.label(old)} → #{TodoMe.Core.Status.label(new)}"
  end

  defp priority_log(tidbit, new) do
    case TodoMe.Core.Query.int_priority(tidbit) do
      ^new -> nil
      old -> "Priority: #{priority_label(old)} → #{priority_label(new)}"
    end
  end

  defp priority_label(nil), do: "none"
  defp priority_label(priority), do: "P#{priority}"

  defp date_log(before, key, date) do
    label = if key == "due_date", do: "Due", else: "Planned"
    # A legacy week plan reads as its week, so the day it starts on is a change.
    old = if key == "due_date", do: due_day(before), else: TodoMe.Core.Dates.planned_label(before)
    new = date && Date.to_iso8601(date)

    cond do
      old == new -> nil
      is_nil(old) -> "#{label} set to #{new}"
      is_nil(new) -> "#{label} cleared (was #{old})"
      true -> "#{label}: #{old} → #{new}"
    end
  end

  defp description_log(%{data: text}, text), do: nil
  defp description_log(_tidbit, _text), do: "Description edited"

  # One line per field the editor's Save actually changed, in the order the
  # fields are written.
  defp details_logs(before, attrs) do
    [
      title_log(before, Map.get(attrs, :title, :unchanged)),
      if(Map.has_key?(attrs, :description),
        do: description_log(before, attrs.description)
      ),
      if(Map.has_key?(attrs, :priority), do: priority_log(before, attrs.priority)),
      if(Map.has_key?(attrs, :due_date), do: date_log(before, "due_date", attrs.due_date)),
      if(Map.has_key?(attrs, :planned_date),
        do: date_log(before, "planned_date", attrs.planned_date)
      ),
      if(Map.has_key?(attrs, :status), do: status_log(before.status, attrs.status)),
      tags_log(before, Map.get(attrs, :tags, :unchanged))
    ]
  end

  defp title_log(_before, :unchanged), do: nil

  defp title_log(before, title) do
    case TodoMe.Core.Validate.title(title) do
      same when same == before.title -> nil
      new -> "Renamed from \"#{before.title}\" to \"#{new}\""
    end
  end

  defp tags_log(_before, :unchanged), do: nil

  defp tags_log(before, labels) do
    old = TodoMe.Core.Tags.editor_tags(before.tags)
    new = TodoMe.Core.Tags.editor_tags(TodoMe.Core.Tags.replace_editor_tags(before.tags, labels))

    case Enum.map(new -- old, &"+#{&1}") ++ Enum.map(old -- new, &"−#{&1}") do
      [] -> nil
      changes -> "Tags: " <> Enum.join(changes, ", ")
    end
  end

  # ── new-record params ─────────────────────────────────────────────────────

  defp put_new_meta(params, form) do
    meta =
      %{}
      |> put_meta_key("priority", Map.get(form, :priority))
      |> put_meta_key("due_date", Map.get(form, :due_date))
      |> put_meta_key("planned_date", Map.get(form, :planned_date))
      |> Enum.reject(fn {_key, value} -> is_nil(value) end)
      |> Map.new()

    if meta == %{}, do: params, else: Map.put(params, :meta, meta)
  end

  # User tags plus, when the form carries a due date, its ISO tag — the
  # producer half of the constellation's loose date system, same as
  # `also_date_tag/2` on the setter path. `Memelex.My.TODOs.new/1` adds
  # `#TODO` itself.
  defp put_new_tags(params, form) do
    date_tags =
      case Map.get(form, :due_date) do
        %Date{} = date -> [Date.to_iso8601(date)]
        _no_date -> []
      end

    tags =
      form
      |> Map.get(:tags, [])
      |> Enum.filter(&(is_binary(&1) and String.trim(&1) != ""))
      |> Enum.map(&String.trim/1)
      |> Kernel.++(date_tags)
      |> Enum.uniq()

    if tags == [], do: params, else: Map.put(params, :tags, tags)
  end

  # A subtask is a typed `subtask_of` link to its parent and nothing else
  # (QA B-076, the user's "Typed link only"). Memelex saves `links:` in the
  # create's own transaction, so the child never exists without its parent.
  defp put_new_parent_link(params, form) do
    case Map.get(form, :parent_uuid) do
      parent when is_binary(parent) ->
        Map.put(params, :links, [%{uuid: parent, kind: "subtask_of"}])

      _top_level ->
        params
    end
  end

  defp put_new_status(params, form) do
    case Map.get(form, :status) do
      status when status in @statuses -> Map.put(params, :status, status)
      _untriaged -> params
    end
  end

  defp put_meta_key(meta, _key, :unchanged), do: meta
  defp put_meta_key(meta, key, value), do: Map.put(meta, key, value)

  # ── validation ────────────────────────────────────────────────────────────

  defp validate_details(attrs) do
    cond do
      Map.has_key?(attrs, :title) and
          (not is_binary(attrs.title) or TodoMe.Core.Validate.blank?(attrs.title)) ->
        {:error, "Title can't be blank"}

      Map.has_key?(attrs, :description) and not is_binary(attrs.description) ->
        {:error, "Description must be text"}

      Map.has_key?(attrs, :priority) and
          not (is_nil(attrs.priority) or (is_integer(attrs.priority) and attrs.priority >= 1)) ->
        {:error, "Priority must be a positive integer"}

      Map.has_key?(attrs, :status) and not TodoMe.Core.Status.valid?(attrs.status) ->
        {:error, "Invalid status"}

      Map.has_key?(attrs, :tags) and not is_list(attrs.tags) ->
        {:error, "Tags must be a list"}

      Map.has_key?(attrs, :due_date) and
          not (is_nil(attrs.due_date) or is_struct(attrs.due_date, Date)) ->
        {:error, "Invalid due date"}

      Map.has_key?(attrs, :planned_date) and
          not (is_nil(attrs.planned_date) or is_struct(attrs.planned_date, Date)) ->
        {:error, "Invalid planned date"}

      true ->
        :ok
    end
  end

  defp safely(fun) do
    fun.()
  rescue
    # The message is shown on the status bar's one line. Exqlite puts the
    # SQL statement on a second one, which was drawn half off the window
    # (QA B-435): the log keeps it all, the person gets the first line.
    exception ->
      message = Exception.message(exception)
      Logger.warning("Memex call raised: " <> message)
      {:error, message |> String.trim() |> String.split("\n", parts: 2) |> hd()}
  catch
    kind, reason -> {:error, Exception.format_banner(kind, reason)}
  end

  defp format_reason(reason) when is_binary(reason), do: reason
  defp format_reason(reason), do: inspect(reason)
end
