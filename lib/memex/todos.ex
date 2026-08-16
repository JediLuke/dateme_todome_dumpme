defmodule TodoMe.Memex.TODOs do
  @moduledoc """
  TodoMe's guarded read/write facade over Memelex.

  This is the only application module, alongside `TodoMe.Memex.Boot`, that
  calls Memelex application APIs. All writes normalize failures into error
  tuples so a bad storage operation cannot crash a RadixCache store.
  """

  @statuses ~w(pending in_progress blocked done cancelled)

  def fetch_all do
    statuses = persisted_statuses()

    Enum.map(Memelex.My.TODOs.all(), fn tidbit ->
      case Map.fetch(statuses, tidbit.uuid) do
        {:ok, status} -> %{tidbit | status: status}
        :error -> tidbit
      end
    end)
  end

  def get(uuid) when is_binary(uuid) do
    safely(fn ->
      tidbit = Memelex.My.Wiki.get!(%{uuid: uuid})

      case Map.fetch(persisted_statuses(), uuid) do
        {:ok, status} -> {:ok, %{tidbit | status: status}}
        :error -> {:ok, tidbit}
      end
    end)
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
        persist_created_status(tidbit, Map.get(form, :status))
      end
    end)
  end

  def set_status(uuid, status) when is_binary(uuid) and status in @statuses do
    with {:ok, tidbit} <- get(uuid), :ok <- persist_status(uuid, status) do
      {:ok, %{tidbit | status: status}}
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

        with {:ok, saved} <- Memelex.My.Wiki.save(updated),
             {:ok, saved} <- maybe_set_status(saved, Map.get(attrs, :status, :unchanged)) do
          {:ok, saved}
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
          {:ok, _deleted_row} -> delete_persisted_status(uuid, tidbit)
          :ok -> delete_persisted_status(uuid, tidbit)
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

      Map.has_key?(attrs, :status) and attrs.status not in @statuses ->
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

  defp maybe_set_status(tidbit, :unchanged), do: {:ok, tidbit}

  defp maybe_set_status(tidbit, status) when status in @statuses do
    case persist_status(tidbit.uuid, status) do
      :ok -> {:ok, %{tidbit | status: status}}
      {:error, _} = error -> error
    end
  end

  defp persist_created_status(tidbit, status) when status in @statuses do
    case persist_status(tidbit.uuid, status) do
      :ok -> {:ok, %{tidbit | status: status}}
      {:error, _} = error -> error
    end
  end

  defp persist_created_status(tidbit, _status), do: {:ok, tidbit}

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

  # Compatibility storage for the pinned Memelex SQLite backend, whose schema
  # currently omits TidBit.status even though the public setter updates it.
  # This keeps canonical status on the TidBit struct without writing legacy
  # meta["status"]. Remove when Memelex persists the canonical field itself.
  defp persisted_statuses do
    with :ok <- ensure_status_table(),
         {:ok, %{rows: rows}} <-
           Ecto.Adapters.SQL.query(
             Memelex.Repo,
             "SELECT uuid, status FROM todome_todo_statuses",
             []
           ) do
      Map.new(rows, fn [uuid, status] -> {uuid, status} end)
    else
      _error -> %{}
    end
  end

  defp persist_status(uuid, status) do
    with :ok <- ensure_status_table(),
         {:ok, _result} <-
           Ecto.Adapters.SQL.query(
             Memelex.Repo,
             """
             INSERT INTO todome_todo_statuses(uuid, status) VALUES (?, ?)
             ON CONFLICT(uuid) DO UPDATE SET status = excluded.status
             """,
             [uuid, status]
           ) do
      :ok
    else
      {:error, reason} -> {:error, format_reason(reason)}
    end
  end

  defp delete_persisted_status(uuid, tidbit) do
    with :ok <- ensure_status_table(),
         {:ok, _result} <-
           Ecto.Adapters.SQL.query(
             Memelex.Repo,
             "DELETE FROM todome_todo_statuses WHERE uuid = ?",
             [uuid]
           ) do
      {:ok, tidbit}
    else
      {:error, reason} -> {:error, format_reason(reason)}
    end
  end

  defp ensure_status_table do
    case Ecto.Adapters.SQL.query(
           Memelex.Repo,
           """
           CREATE TABLE IF NOT EXISTS todome_todo_statuses (
             uuid TEXT PRIMARY KEY,
             status TEXT NOT NULL
           )
           """,
           []
         ) do
      {:ok, _result} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end
end
