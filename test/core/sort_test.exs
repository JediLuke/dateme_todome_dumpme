defmodule TodoMe.Core.SortTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Sort
  alias TodoMe.TestSupport.TidBitFactory

  test "priority directions always put nils last" do
    p1 = todo("p1", 1)
    p8 = todo("p8", 8)
    none = TidBitFactory.build(%{title: "none"})

    assert titles(Sort.apply([none, p8, p1], :priority_high)) == ["p1", "p8", "none"]
    assert titles(Sort.apply([none, p1, p8], :priority_low)) == ["p8", "p1", "none"]
  end

  test "date sorting accepts ISO strings and leaves malformed dates last" do
    newest = TidBitFactory.build(%{title: "new", created: "2026-03-01T00:00:00Z"})
    oldest = TidBitFactory.build(%{title: "old", created: ~U[2025-01-01 00:00:00Z]})
    bad = TidBitFactory.build(%{title: "bad", created: "invalid"})

    assert titles(Sort.apply([bad, oldest, newest], :date_newest)) == ["new", "old", "bad"]
    assert titles(Sort.apply([bad, newest, oldest], :date_oldest)) == ["old", "new", "bad"]
  end

  test "title sorting is case-insensitive in both directions" do
    alpha = TidBitFactory.build(%{title: "alpha"})
    beta = TidBitFactory.build(%{title: "Beta"})
    zulu = TidBitFactory.build(%{title: "zulu"})

    assert titles(Sort.apply([zulu, beta, alpha], :title_asc)) == ["alpha", "Beta", "zulu"]
    assert titles(Sort.apply([alpha, beta, zulu], :title_desc)) == ["zulu", "Beta", "alpha"]
  end

  defp todo(title, priority),
    do: TidBitFactory.build(%{title: title, meta: [%{"priority" => priority}]})

  defp titles(todos), do: Enum.map(todos, & &1.title)
end
