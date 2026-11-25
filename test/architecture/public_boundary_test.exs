defmodule TodoMe.PublicBoundaryTest do
  @moduledoc """
  The exported surface is an architectural decision, so it is asserted
  literally: adding an export must be a deliberate edit here, not a quiet
  side effect of making one module reach another.
  """
  use ExUnit.Case, async: true

  @approved_exports [
    "Elixir.RadixCache.Sources",
    "Elixir.RadixCache.TodoStore",
    "Elixir.RadixCache.ViewStore",
    "Elixir.GUI.Components.TodoListPane",
    "Elixir.GUI.Components.TodoDetailsPane",
    "Elixir.GUI.Components.KanbanPane",
    # The whole app as one component for a host (Merlinex's Todos view). It
    # runs RootScene's code but is not RootScene: the window stays private.
    "Elixir.GUI.Components.Workspace"
  ]

  test "the public boundary exports exactly the approved modules" do
    assert exports() == @approved_exports
  end

  test "storage and the standalone window stay private" do
    for forbidden <- ["Memex", "RootScene", "Core", "Boot"] do
      refute Enum.any?(exports(), &String.contains?(&1, forbidden)),
             "#{forbidden} must not be exported: a host reaches TODOs through store " <>
               "actions and provides its own viewport"
    end
  end

  defp exports do
    TodoMe.__info__(:attributes)
    |> Keyword.fetch!(Boundary)
    |> List.first()
    |> Map.fetch!(:opts)
    |> Keyword.fetch!(:exports)
    |> Enum.map(&Atom.to_string/1)
  end
end
