defmodule TodoMe.RadixCache.Supervisor do
  @moduledoc """
  Supervises TodoMe's persistent frontend state tree.

  Stores own retained Scenic.PubSub sources and outlive disposable GUI
  components. Store children are added by their implementation tickets.
  """

  use Supervisor

  def start_link(opts) do
    Supervisor.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl Supervisor
  def init(_opts) do
    # Start Scenic.PubSub here so RadixCache stores can register before Scenic
    # boots. The scenic fork skips its own start when one is already running.
    ensure_scenic_pubsub()

    children = [
      {TodoMe.RadixCache.ViewStore, []},
      {TodoMe.RadixCache.TodoStore, []},
      {TodoMe.RadixCache.EditDraftStore, []}
    ]

    Supervisor.init(children, strategy: :one_for_one)
  end

  defp ensure_scenic_pubsub do
    case GenServer.whereis(Scenic.PubSub) do
      nil -> Scenic.PubSub.start_link([])
      _pid -> :ok
    end
  end
end
