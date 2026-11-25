defmodule TodoMe.Memex.EventListener do
  @moduledoc "Refreshes TodoStore when Memelex announces external changes."

  use GenServer
  require Logger

  @topic :memelex

  def start_link(_args), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)

  @impl GenServer
  def init(_args) do
    EventBus.subscribe({__MODULE__, ["memelex"]})
    {:ok, %{}}
  end

  def process({@topic, _id} = event_shadow) do
    %EventBus.Model.Event{topic: @topic, data: memelex_event} = EventBus.fetch_event(event_shadow)
    _result = do_process(memelex_event)
    EventBus.mark_as_completed({__MODULE__, event_shadow})
  end

  defp do_process({event, _tidbit}) when event in [:tidbit_saved, :tidbit_deleted] do
    case Process.whereis(TodoMe.RadixCache.TodoStore) do
      pid when is_pid(pid) -> TodoMe.RadixCache.TodoStore.refresh()
      nil -> :ignore
    end
  end

  # A memex loaded or closed in the host (Merlinex's Open / New / Close
  # Memex) or here: the store follows it (Merlinex M-131).
  defp do_process({:wiki_loaded, _count}) do
    %{memex_directory: directory} = Memelex.current_environment()

    case Process.whereis(TodoMe.RadixCache.TodoStore) do
      pid when is_pid(pid) -> TodoMe.RadixCache.TodoStore.memex_loaded(directory)
      nil -> :ignore
    end
  end

  defp do_process({:memex_closed, _name}) do
    case Process.whereis(TodoMe.RadixCache.TodoStore) do
      pid when is_pid(pid) -> TodoMe.RadixCache.TodoStore.memex_closed()
      nil -> :ignore
    end
  end

  defp do_process(other) do
    Logger.debug("TodoMe ignored Memelex event: #{inspect(other)}")
    :ignore
  end
end
