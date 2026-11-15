defmodule TodoMe.Core.Sort do
  @moduledoc "Stable, nil-safe ordering for filtered TODO collections."

  alias TodoMe.Core.{Clock, Dates, Query}

  @doc """
  The order the store holds the collection in: by creation, then uuid.

  Memelex returns its records grouped by status, so holding them as given let
  a status change move a TODO under the Default sort (which is this order) and
  among the ties of every other sort, which are stable (QA B-065).
  """
  def canonical(todos) do
    Enum.sort_by(todos, fn tidbit ->
      case Query.created_key(tidbit) do
        {:ok, value} -> {0, value, tidbit.uuid}
        :missing -> {1, 0, tidbit.uuid}
      end
    end)
  end

  def apply(todos, :default), do: todos

  # The tuple's first element parks unassigned priorities after every assigned
  # one in both directions — sorting nil-last is not the same question as
  # sorting high-first.
  #
  # A LOWER number is a HIGHER priority: P1 is labelled "now" in the ladder,
  # `Query.apply(:high_priority)` selects 1..8, and `{:top_priority, n}` sorts
  # *ascending*. So "Priority (high first)" is the ascending sort — P1, P2,
  # P3… — and the negation belongs to `:priority_low`. This exact fix was made
  # once before (2026-08-18) and reverted the wrong way: the comment that used
  # to sit here argued from "negating reverses the order", which is true, and
  # concluded the negation belonged to `:priority_high`, which is only true
  # when a bigger number means more urgent. It does not, anywhere in this app.
  #
  # Both priority sorts, and Due date, answer "what next?", so a done or
  # cancelled TODO is filed after every open one, in the same order among
  # themselves (QA Q-042). The sorts for finding a TODO leave it where it falls.
  def apply(todos, :priority_high) do
    Enum.sort_by(todos, fn tidbit ->
      case Query.int_priority(tidbit) do
        nil -> {finished(tidbit), 1, 0}
        priority -> {finished(tidbit), 0, priority}
      end
    end)
  end

  def apply(todos, :priority_low) do
    Enum.sort_by(todos, fn tidbit ->
      case Query.int_priority(tidbit) do
        nil -> {finished(tidbit), 1, 0}
        priority -> {finished(tidbit), 0, -priority}
      end
    end)
  end

  def apply(todos, :date_newest), do: sort_date(todos, :desc)
  def apply(todos, :date_oldest), do: sort_date(todos, :asc)
  # By the action date (due, else planned), the day the card's label names,
  # so overdue comes first and undated last; same day, by title (QA Q-030).
  # Overdue goes first by rule, not by date: a plan for the week under way
  # names its Sunday, already gone, yet isn't overdue (QA B-247).
  def apply(todos, :due_soonest) do
    today = Clock.today()

    Enum.sort_by(todos, fn tidbit ->
      title = title_key(tidbit)

      case tidbit |> Dates.action_date() |> Dates.to_date() do
        %Date{} = day ->
          late = if Dates.overdue?(tidbit, today), do: 0, else: 1
          {finished(tidbit), 0, late, Date.to_gregorian_days(day), title}

        nil ->
          {finished(tidbit), 1, 0, 0, title}
      end
    end)
  end

  def apply(todos, :title_asc), do: Enum.sort_by(todos, &title_key/1)
  def apply(todos, :title_desc), do: Enum.sort_by(todos, &title_key/1, :desc)

  @doc """
  The sort key for a label: the title sort's folding, with the exact spelling
  breaking a tie, so "Work" and "work" keep one order (QA Q-043).
  """
  def text_key(text), do: {fold(text), text}

  # Case-insensitive, and an accented letter is filed with its base letter:
  # "Écrire" among the E's, not after "Zebra" (QA B-227). The plain downcased
  # title breaks a tie, so "eclair" and "éclair" keep one order.
  defp title_key(%{title: title}), do: {fold(title), String.downcase(title || "")}

  # Bytes that aren't UTF-8 can't be decomposed, so they sort as they are.
  # "ß" files as "ss", and a run of digits as its number, so "Item 2" comes
  # before "item 10" (QA B-277).
  defp fold(text) do
    down = String.downcase(text || "")

    case :unicode.characters_to_nfd_binary(down) do
      decomposed when is_binary(decomposed) ->
        decomposed
        |> String.replace(~r/\p{Mn}/u, "")
        |> String.replace("ß", "ss")
        |> String.replace(~r/\d+/, &number_key/1)

      _not_utf8 ->
        down
    end
  end

  # Leading zeros dropped and the length put first, so a longer number files
  # after a shorter one while a digit still sorts where its character does.
  defp number_key(digits) do
    digits = String.trim_leading(digits, "0")
    String.pad_leading(Integer.to_string(byte_size(digits)), 3, "0") <> digits
  end

  defp finished(%{status: status}) when status in ["done", "cancelled"], do: 1
  defp finished(_tidbit), do: 0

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
