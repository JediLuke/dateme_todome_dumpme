defmodule TodoMe.RadixCache.Sources do
  @moduledoc """
  The single place TodoMe RadixCache Scenic.PubSub source ids are minted.
  """

  @doc "TODO collection and query snapshot source"
  def todos, do: :radix_todos

  @doc "UI chrome snapshot source"
  def view, do: :radix_todo_view
end
