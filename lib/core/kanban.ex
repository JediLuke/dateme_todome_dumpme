defmodule TodoMe.Core.Kanban do
  @moduledoc "Groups one TODO collection into TodoMe's five ordered columns."

  alias TodoMe.Core.{Query, Sort}

  @columns [
    {:untriaged, "Untriaged"},
    {:in_progress, "In progress"},
    {:blocked, "Blocked"},
    {:done, "Done"},
    {:cancelled, "Cancelled"}
  ]

  @doc """
  Each column follows the list's Sort box (QA Q-038); under `:default` the
  board keeps its own order, priority and then newest (PLAN.md's board).

  `waiting` is `Blockers.waiting_counts/1`: an open TODO waiting on a
  blocker is drawn in Blocked instead of its status's column, its status
  untouched; a done or cancelled one stays where its status puts it (QA
  B-275, U-011).
  """
  def columns(todos, sort \\ :default, waiting \\ %{}) do
    Enum.map(@columns, fn {key, title} ->
      items = todos |> Enum.filter(&(column_key(&1, waiting) == key)) |> order(sort)
      {key, title, items}
    end)
  end

  defp order(items, :default) do
    items
    |> Sort.apply(:date_newest)
    |> Enum.sort_by(fn tidbit ->
      case Query.int_priority(tidbit) do
        nil -> {1, 0}
        priority -> {0, priority}
      end
    end)
  end

  defp order(items, sort), do: Sort.apply(items, sort)

  defp column_key(%Memelex.TidBit{uuid: uuid} = tidbit, waiting) do
    case status_column(tidbit) do
      key when key in [:done, :cancelled] -> key
      key -> if Map.has_key?(waiting, uuid), do: :blocked, else: key
    end
  end

  @doc "The column a TODO's own status files it under, ignoring blockers."
  def status_column(%Memelex.TidBit{status: "in_progress"}), do: :in_progress
  def status_column(%Memelex.TidBit{status: "blocked"}), do: :blocked
  def status_column(%Memelex.TidBit{status: "done"}), do: :done
  def status_column(%Memelex.TidBit{status: "cancelled"}), do: :cancelled
  def status_column(%Memelex.TidBit{}), do: :untriaged
end
