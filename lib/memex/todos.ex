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

  @statuses TodoMe.Core.Status.all()

  @doc """
  Every `#TODO` TidBit.

  Returns `{:error, message}` rather than raising: `Memelex.My.TODOs.all/0`
  walks user data, and some of its filters raise on unexpected date shapes.
  """
  @spec fetch_all() :: {:ok, [%Memelex.TidBit{}]} | {:error, String.t()}
  def fetch_all do
    safely(fn -> {:ok, Memelex.My.TODOs.all()} end)
  end

  @spec get(binary()) :: {:ok, %Memelex.TidBit{}} | {:error, String.t()}
  def get(uuid) when is_binary(uuid) do
    safely(fn -> {:ok, Memelex.My.Wiki.get!(%{uuid: uuid})} end)
  end

  @doc """
  Creates a TODO from a form map in one write.

  `Memelex.My.TODOs.new/1` accepts `meta:` and `status:` alongside the title
  and body and returns the saved TidBit, so priority, dates and status all
  land in the same row — one storage write and one `:tidbit_saved` event.
  """
  def create(%{title: title} = form) when is_binary(title) do
    safely(fn ->
      params =
        %{title: String.trim(title), data: Map.get(form, :description) || ""}
        |> put_new_meta(form)
        |> put_new_status(form)

      {:ok, Memelex.My.TODOs.new(params)}
    end)
  end

  def set_status(uuid, status) when is_binary(uuid) and (is_nil(status) or status in @statuses) do
    with {:ok, tidbit} <- get(uuid) do
      safely(fn -> write_status(tidbit, status) end)
    end
  end

  def set_priority(uuid, priority)
      when is_binary(uuid) and (is_nil(priority) or (is_integer(priority) and priority >= 1)) do
    with {:ok, tidbit} <- get(uuid) do
      safely(fn -> write_priority(tidbit, priority) end)
    end
  end

  def set_due_date(uuid, date) when is_binary(uuid) and (is_nil(date) or is_struct(date, Date)) do
    merge_meta(uuid, %{"due_date" => date})
  end

  def set_planned_date(uuid, date)
      when is_binary(uuid) and (is_nil(date) or is_struct(date, Date)) do
    merge_meta(uuid, %{"planned_date" => date})
  end

  def set_description(uuid, text) when is_binary(uuid) and is_binary(text) do
    with {:ok, tidbit} <- get(uuid) do
      safely(fn -> {:ok, Memelex.My.TODOs.set_description(tidbit, text)} end)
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
         {:ok, tidbit} <- get(uuid) do
      safely(fn ->
        tidbit
        |> apply_title(Map.get(attrs, :title, :unchanged))
        |> then_apply(&apply_description(&1, Map.get(attrs, :description, :unchanged)))
        |> then_apply(&apply_meta(&1, attrs))
        |> then_apply(&apply_status(&1, Map.get(attrs, :status, :unchanged)))
      end)
    end
  end

  def mark_complete(uuid) when is_binary(uuid), do: set_status(uuid, "done")

  @doc "Soft-deletes a TODO (Memelex sets `deleted?`/`deleted_at`)."
  def delete(uuid) when is_binary(uuid) do
    with {:ok, tidbit} <- get(uuid) do
      safely(fn ->
        case Memelex.My.Wiki.delete(tidbit) do
          {:ok, _deleted_row} -> {:ok, tidbit}
          :ok -> {:ok, tidbit}
          {:error, reason} -> {:error, format_reason(reason)}
        end
      end)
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
    trimmed = String.trim(title)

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

  # Chains canonical modifications, each of which returns {:ok, tidbit}, so a
  # failure part-way through stops rather than writing the rest.
  defp then_apply({:ok, tidbit}, fun), do: fun.(tidbit)
  defp then_apply({:error, _reason} = error, _fun), do: error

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
          (not is_binary(attrs.title) or String.trim(attrs.title) == "") ->
        {:error, "Title can't be blank"}

      Map.has_key?(attrs, :description) and not is_binary(attrs.description) ->
        {:error, "Description must be text"}

      Map.has_key?(attrs, :priority) and
          not (is_nil(attrs.priority) or (is_integer(attrs.priority) and attrs.priority >= 1)) ->
        {:error, "Priority must be a positive integer"}

      Map.has_key?(attrs, :status) and not TodoMe.Core.Status.valid?(attrs.status) ->
        {:error, "Invalid status"}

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
    exception -> {:error, Exception.message(exception)}
  catch
    kind, reason -> {:error, Exception.format_banner(kind, reason)}
  end

  defp format_reason(reason) when is_binary(reason), do: reason
  defp format_reason(reason), do: inspect(reason)
end
