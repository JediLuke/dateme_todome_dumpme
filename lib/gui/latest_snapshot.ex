defmodule TodoMe.GUI.LatestSnapshot do
  @moduledoc """
  Skip to the newest TODO snapshot already waiting in a pane's mailbox.

  A pane that rebuilds every row for each `:radix_todos` snapshot falls
  behind a burst of writes: a delete publishes a snapshot, a rebuild of 1009
  rows took longer than the store took to publish the next, and each queued
  snapshot holds the whole collection, so the queue made every collection
  slower still. After `bulk 1000` and a reset the list was hundreds of
  snapshots behind, drawing rows deleted minutes before over a status bar
  that said "9 of 9 TODOs", and it went on losing ground (QA F-005, T-69).

  A snapshot is whole, so a later one makes every earlier one moot. `latest/1`
  takes the newest that has already arrived and drops the ones before it.
  Nothing else in the mailbox is passed over or reordered, and it never
  waits: with nothing newer queued it returns what it was given.
  """

  @doc "The newest `:radix_todos` snapshot queued for this process, or `todos`."
  def latest(todos) do
    receive do
      {{Scenic.PubSub, :data}, {:radix_todos, newer, _ts}} -> latest(newer)
    after
      0 -> todos
    end
  end
end
