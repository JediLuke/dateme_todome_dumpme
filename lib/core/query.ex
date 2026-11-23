defmodule TodoMe.Core.Query do
  @moduledoc """
  Applies TodoMe's closed filter vocabulary without calling Memelex storage.

  Legacy string priorities are display-only and therefore count as unassigned
  for filtering and sorting; they appear in `:needs_triage`.
  """

  alias TodoMe.Core.{Clock, Dates}

  @doc """
  How much is open across the whole collection, for the status bar (T-98):
  `%{open:, late:, due_today:}`. Late and due today are what each row's own
  date says (`Dates.cue/3`), so the bar never counts a TODO the list doesn't
  call late or due today. Done and cancelled count nowhere.
  """
  def counts(todos, today \\ Clock.today()) do
    Enum.reduce(todos, %{open: 0, late: 0, due_today: 0}, fn todo, acc ->
      if terminal?(todo) do
        acc
      else
        case Dates.cue(todo, true, today) do
          {:overdue, _label} -> %{acc | open: acc.open + 1, late: acc.late + 1}
          {:today, _label} -> %{acc | open: acc.open + 1, due_today: acc.due_today + 1}
          _other -> %{acc | open: acc.open + 1}
        end
      end
    end)
  end

  def apply(todos, :all), do: todos

  def apply(todos, :active) do
    Enum.filter(todos, &(status(&1) in [nil, "in_progress"]))
  end

  # Open work only, as the Filter preset's `is:open priority:<=8` (QA Q-019).
  def apply(todos, :high_priority) do
    Enum.filter(todos, fn todo ->
      case int_priority(todo) do
        priority when priority in 1..8 -> not terminal?(todo)
        _ -> false
      end
    end)
  end

  def apply(todos, {:top_priority, count}) when is_integer(count) and count > 0 do
    todos
    |> Enum.reject(&(is_nil(int_priority(&1)) or terminal?(&1)))
    |> Enum.sort_by(&int_priority/1)
    |> Enum.take(count)
  end

  def apply(todos, :needs_triage) do
    Enum.filter(todos, &(is_nil(int_priority(&1)) and not terminal?(&1)))
  end

  def apply(todos, :done), do: Enum.filter(todos, &(status(&1) == "done"))
  def apply(todos, :cancelled), do: Enum.filter(todos, &(status(&1) == "cancelled"))

  def apply(todos, :overdue) do
    Enum.filter(todos, &(Dates.overdue?(&1) and not terminal?(&1)))
  end

  def apply(todos, :this_week), do: in_range(todos, Dates.week_range())
  def apply(todos, :this_month), do: in_range(todos, Dates.month_range())
  def apply(todos, :next_30_days), do: in_range(todos, Dates.next_days_range(30))

  def apply(todos, {:newest, count}) when is_integer(count) and count > 0 do
    todos |> sort_created(:desc) |> Enum.take(count)
  end

  def apply(todos, {:oldest, count}) when is_integer(count) and count > 0 do
    todos |> sort_created(:asc) |> Enum.take(count)
  end

  def apply(todos, {:random, count}) when is_integer(count) and count > 0 do
    Enum.take_random(todos, count)
  end

  # The same seed draws the same sample from the same TODOs, whatever order
  # they arrive in, so a store that holds the seed keeps a "Random 20" put
  # while its rows are completed and edited (QA B-064).
  def apply(todos, {:random, count, seed}) when is_integer(count) and count > 0 do
    todos |> Enum.sort_by(&:erlang.phash2({seed, &1.uuid})) |> Enum.take(count)
  end

  @doc """
  The canonical integer priority, or `nil`.

  Read from `meta` here rather than through `Memelex.TidBit.priority/1` so the
  pure core has no runtime call into Memelex: `TodoMe.Core` is compiled with no
  Memelex dependency, and this function runs for every row of every render.
  Legacy string priorities (`"high"`) are display-only and count as unassigned.
  """
  def int_priority(%Memelex.TidBit{meta: meta}) do
    case meta_value(meta, "priority") do
      priority when is_integer(priority) -> priority
      _legacy_or_missing -> nil
    end
  end

  defp meta_value([meta | _rest], key) when is_map(meta), do: Map.get(meta, key)
  defp meta_value(meta, key) when is_map(meta), do: Map.get(meta, key)
  defp meta_value(_meta, _key), do: nil

  def search(todos, query) when query in [nil, ""], do: todos

  def search(todos, query) when is_binary(query) do
    needle = query |> String.trim() |> String.downcase()

    if needle == "" do
      todos
    else
      Enum.filter(todos, fn todo ->
        haystack = String.downcase("#{todo.title || ""}\n#{todo.data || ""}")
        String.contains?(haystack, needle)
      end)
    end
  end

  def created_key(%Memelex.TidBit{created: created}) do
    case Dates.parse(created) do
      %DateTime{} = datetime -> {:ok, DateTime.to_unix(datetime, :microsecond)}
      %Date{} = date -> {:ok, Date.diff(date, ~D[0000-01-01]) * 86_400_000_000}
      nil -> :missing
    end
  end

  # A range holds a TODO when either its due or its planned date falls in
  # it, so "This week" lists what is planned this week but due later
  # (QA Q-018). Overdue still reads the action date. A plan counts for its
  # whole span, so a week plan that began last month is in This month (QA
  # B-365).
  defp in_range(todos, range) do
    Enum.filter(todos, fn tidbit ->
      due =
        case tidbit |> Dates.due_date() |> Dates.to_date() do
          %Date{} = date -> %{start: date, end: date}
          nil -> nil
        end

      [due, Dates.planned_span(tidbit)]
      |> Enum.reject(&is_nil/1)
      |> Enum.any?(&Dates.overlaps?(&1, range))
    end)
  end

  defp sort_created(todos, direction) do
    Enum.sort_by(todos, &created_sort_key(&1, direction))
  end

  defp created_sort_key(tidbit, :asc) do
    case created_key(tidbit) do
      {:ok, value} -> {0, value}
      :missing -> {1, 0}
    end
  end

  defp created_sort_key(tidbit, :desc) do
    case created_key(tidbit) do
      {:ok, value} -> {0, -value}
      :missing -> {1, 0}
    end
  end

  defp terminal?(todo), do: status(todo) in ["done", "cancelled"]

  # The column only: a leftover legacy meta["status"] is ignored (QA B-050).
  defp status(%Memelex.TidBit{status: status}), do: status
end
