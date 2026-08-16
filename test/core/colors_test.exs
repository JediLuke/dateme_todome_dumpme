defmodule TodoMe.Core.ColorsTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Colors
  alias TodoMe.TestSupport.TidBitFactory

  test "uses semantic status colors and legacy status only as fallback" do
    assert Colors.card_fill(todo("done")) == :green
    assert Colors.card_fill(todo("blocked")) == :orange
    assert Colors.card_fill(todo("in_progress")) == :yellow
    assert Colors.card_fill(todo("cancelled")) == :dark_slate_gray
    assert Colors.card_fill(TidBitFactory.build(%{meta: [%{"status" => "done"}]})) == :green

    canonical = TidBitFactory.build(%{status: "blocked", meta: [%{"status" => "done"}]})
    assert Colors.card_fill(canonical) == :orange
  end

  test "done beats overdue and overdue beats in progress" do
    overdue_meta = [%{"due_date" => ~D[2020-01-01]}]
    done = TidBitFactory.build(%{status: "done", meta: overdue_meta})
    progress = TidBitFactory.build(%{status: "in_progress", meta: overdue_meta})

    assert Colors.card_fill(done, ~D[2026-01-01]) == :green
    assert Colors.card_fill(progress, ~D[2026-01-01]) == :red
  end

  defp todo(status), do: TidBitFactory.build(%{status: status})

  test "overdue outranks blocked and in_progress but not done" do
    yesterday = Date.add(Date.utc_today(), -1)

    overdue_blocked =
      TidBitFactory.build(%{status: "blocked", meta: [%{"due_date" => yesterday}]})

    overdue_done = TidBitFactory.build(%{status: "done", meta: [%{"due_date" => yesterday}]})

    assert Colors.card_fill(overdue_blocked) == :red
    assert Colors.card_fill(overdue_done) == :green
  end

  test "a cancelled card is muted rather than coloured by its dates" do
    assert Colors.card_fill(TidBitFactory.build(%{status: "cancelled"})) == :dark_slate_gray
  end
end
