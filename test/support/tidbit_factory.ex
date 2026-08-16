defmodule TodoMe.TestSupport.TidBitFactory do
  @moduledoc false

  def build(attrs \\ %{}) do
    now = ~U[2026-01-15 12:00:00Z]

    defaults = %{
      uuid: "todo-#{System.unique_integer([:positive])}",
      title: "A TODO",
      created: now,
      creator: "test",
      modified: now,
      modifier: "test",
      tags: ["#TODO"],
      meta: []
    }

    struct!(Memelex.TidBit, Map.merge(defaults, attrs))
  end
end
