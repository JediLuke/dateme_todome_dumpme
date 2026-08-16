defmodule TodoMe.TestHelpers.MemexSeeder do
  @moduledoc "Creates a deterministic memex fixture for Scenic spex."

  alias TodoMe.Memex.{Boot, TODOs}
  alias TodoMe.RadixCache.TodoStore

  @directory "/tmp/todome_test_memex"
  @seeds [
    %{title: "Water the plants", priority: 1, status: "in_progress"},
    %{title: "Fix the leaking tap", priority: 2, due: :yesterday},
    %{title: "Write TodoMe spex", priority: 3},
    %{title: "Read Widgex guide", priority: 8, status: "blocked"},
    %{title: "Shipped it", priority: 1, status: "done"},
    %{title: "Old idea"},
    %{title: "Cancelled thing", priority: 5, status: "cancelled"}
  ]

  def reset! do
    if is_nil(Process.whereis(TodoStore)) do
      File.rm_rf!(@directory)
      File.mkdir_p!(@directory)
    end

    :ok
  end

  def ensure_seeded! do
    Boot.await_ready!()
    existing = MapSet.new(TODOs.fetch_all(), & &1.title)

    Enum.each(@seeds, fn seed ->
      unless MapSet.member?(existing, seed.title) do
        {:ok, todo} =
          TODOs.create(%{title: seed.title, description: "", priority: Map.get(seed, :priority)})

        if status = Map.get(seed, :status), do: TODOs.set_status(todo.uuid, status)

        if Map.get(seed, :due) == :yesterday,
          do: TODOs.set_due_date(todo.uuid, Date.add(Date.utc_today(), -1))
      end
    end)

    TodoStore.refresh()
    TodoStore.sync()
    :ok
  end
end
