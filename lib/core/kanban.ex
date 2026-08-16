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

  def columns(todos) do
    Enum.map(@columns, fn {key, title} ->
      items =
        todos
        |> Enum.filter(&(column_key(&1) == key))
        |> Sort.apply(:date_newest)
        |> Enum.sort_by(fn tidbit ->
          case Query.int_priority(tidbit) do
            nil -> {1, 0}
            priority -> {0, priority}
          end
        end)

      {key, title, items}
    end)
  end

  defp column_key(%Memelex.TidBit{status: "in_progress"}), do: :in_progress
  defp column_key(%Memelex.TidBit{status: "blocked"}), do: :blocked
  defp column_key(%Memelex.TidBit{status: "done"}), do: :done
  defp column_key(%Memelex.TidBit{status: "cancelled"}), do: :cancelled
  defp column_key(%Memelex.TidBit{}), do: :untriaged
end
