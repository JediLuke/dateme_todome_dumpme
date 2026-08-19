defmodule TodoMe.Core.Sort do
  @moduledoc "Stable, nil-safe ordering for filtered TODO collections."

  alias TodoMe.Core.Query

  def apply(todos, :default), do: todos

  # The tuple's first element parks unassigned priorities after every assigned
  # one in both directions — sorting nil-last is not the same question as
  # sorting high-first. Negating the priority is what reverses the order, so
  # the negation belongs to `:priority_high` ("Priority (high first)").
  def apply(todos, :priority_high) do
    Enum.sort_by(todos, fn tidbit ->
      case Query.int_priority(tidbit) do
        nil -> {1, 0}
        priority -> {0, -priority}
      end
    end)
  end

  def apply(todos, :priority_low) do
    Enum.sort_by(todos, fn tidbit ->
      case Query.int_priority(tidbit) do
        nil -> {1, 0}
        priority -> {0, priority}
      end
    end)
  end

  def apply(todos, :date_newest), do: sort_date(todos, :desc)
  def apply(todos, :date_oldest), do: sort_date(todos, :asc)
  def apply(todos, :title_asc), do: Enum.sort_by(todos, &String.downcase(&1.title || ""))
  def apply(todos, :title_desc), do: Enum.sort_by(todos, &String.downcase(&1.title || ""), :desc)

  defp sort_date(todos, direction) do
    Enum.sort_by(todos, fn tidbit ->
      case Query.created_key(tidbit) do
        :missing -> {1, 0}
        {:ok, value} when direction == :asc -> {0, value}
        {:ok, value} -> {0, -value}
      end
    end)
  end
end
