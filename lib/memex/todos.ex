defmodule TodoMe.Memex.TODOs do
  @moduledoc """
  TodoMe's guarded read/write facade over Memelex.

  This is the only application module, alongside `TodoMe.Memex.Boot`, that
  calls Memelex application APIs. All writes normalize failures into error
  tuples so a bad storage operation cannot crash a RadixCache store.

  Status is canonical on `tidbit.status` and persisted by Memelex itself
  (`tidbits.status`, migration 20260816000001). `nil` means untriaged; the
  vocabulary is `Memelex.TidBit.todo_statuses/0`. TodoMe owns no tables.
  """

  @statuses TodoMe.Core.Status.all()

  def fetch_all, do: Memelex.My.TODOs.all()

  def get(uuid) when is_binary(uuid) do
    safely(fn -> {:ok, Memelex.My.Wiki.get!(%{uuid: uuid})} end)
  end

  def create(%{title: title} = form) when is_binary(title) do
    safely(fn ->
      created =
        Memelex.My.TODOs.new(%{
          title: title,
          data: Map.get(form, :description, "")
        })

      meta =
        created.meta
        |> first_meta()
        |> put_optional("priority", Map.get(form, :priority))

      with {:ok, tidbit} <- Memelex.My.Wiki.save(%{created | meta: [meta]}) do
        write_status(tidbit, Map.get(form, :status))
      end
    end)
  end

  def set_status(uuid, status) when is_binary(uuid) and (is_nil(status) or status in @statuses) do
    with {:ok, tidbit} <- get(uuid) do
      safely(fn -> write_status(tidbit, status) end)
    end
  end

  def set_priority(uuid, priority)
      when is_binary(uuid) and is_integer(priority) and priority >= 1 do
    update_meta(uuid, "priority", priority)
  end

  def set_due_date(uuid, %Date{} = date) when is_binary(uuid) do
    update_meta(uuid, "due_date", date)
  end

  def set_due_date(uuid, nil) when is_binary(uuid), do: update_meta(uuid, "due_date", nil)

  def set_planned_date(uuid, %Date{} = date) when is_binary(uuid) do
    update_meta(uuid, "planned_date", date)
  end

  def set_planned_date(uuid, nil) when is_binary(uuid), do: update_meta(uuid, "planned_date", nil)

  def set_description(uuid, text) when is_binary(uuid) and is_binary(text) do
    with {:ok, tidbit} <- get(uuid) do
      safely(fn -> Memelex.My.Wiki.save(%{tidbit | data: text}) end)
    end
  end

  def update_details(uuid, attrs) when is_binary(uuid) and is_map(attrs) do
    with {:ok, tidbit} <- get(uuid),
         :ok <- validate_details(attrs) do
      safely(fn ->
        meta = first_meta(tidbit.meta)
        meta = put_optional(meta, "priority", Map.get(attrs, :priority, :unchanged))
        meta = put_date(meta, "due_date", Map.get(attrs, :due_date, :unchanged))
        meta = put_date(meta, "planned_date", Map.get(attrs, :planned_date, :unchanged))

        updated = %{
          tidbit
          | title: Map.get(attrs, :title, tidbit.title) |> String.trim(),
            data: Map.get(attrs, :description, tidbit.data || ""),
            meta: [meta]
        }

        with {:ok, saved} <- Memelex.My.Wiki.save(updated) do
          maybe_write_status(saved, Map.get(attrs, :status, :unchanged))
        end
      end)
    end
  end

  def mark_complete(uuid) when is_binary(uuid) do
    set_status(uuid, "done")
  end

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

  defp update_meta(uuid, key, value) do
    with {:ok, tidbit} <- get(uuid) do
      safely(fn ->
        meta = first_meta(tidbit.meta)
        meta = if is_nil(value), do: Map.delete(meta, key), else: Map.put(meta, key, value)
        Memelex.My.Wiki.save(%{tidbit | meta: [meta]})
      end)
    end
  end

  defp validate_details(attrs) do
    cond do
      Map.has_key?(attrs, :title) and
          (not is_binary(attrs.title) or String.trim(attrs.title) == "") ->
        {:error, "Title can't be blank"}

      Map.has_key?(attrs, :description) and not is_binary(attrs.description) ->
        {:error, "Description must be text"}

      Map.has_key?(attrs, :priority) and
          not (is_nil(attrs.priority) or is_integer(attrs.priority)) ->
        {:error, "Priority must be an integer"}

      Map.has_key?(attrs, :status) and
          not (is_nil(attrs.status) or attrs.status in @statuses) ->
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

  # Status goes through Memelex's own setter so every memex client agrees.
  # `Memelex.My.TODOs.set_status/2` returns the bare TidBit and rejects nil;
  # clearing back to untriaged goes through the generic update.
  defp write_status(%Memelex.TidBit{status: status} = tidbit, status), do: {:ok, tidbit}
  defp write_status(tidbit, nil), do: Memelex.My.Wiki.update(tidbit, %{"status" => nil})

  defp write_status(tidbit, status) when status in @statuses do
    {:ok, Memelex.My.TODOs.set_status(tidbit, status)}
  end

  defp maybe_write_status(tidbit, :unchanged), do: {:ok, tidbit}
  defp maybe_write_status(tidbit, status), do: write_status(tidbit, status)

  defp first_meta([meta | _]) when is_map(meta), do: meta
  defp first_meta(_), do: %{}

  defp put_optional(meta, _key, :unchanged), do: meta
  defp put_optional(meta, key, nil), do: Map.delete(meta, key)
  defp put_optional(meta, key, value), do: Map.put(meta, key, value)
  defp put_date(meta, _key, :unchanged), do: meta
  defp put_date(meta, key, nil), do: Map.delete(meta, key)
  defp put_date(meta, key, %Date{} = date), do: Map.put(meta, key, date)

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
