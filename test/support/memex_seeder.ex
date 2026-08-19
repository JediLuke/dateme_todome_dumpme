defmodule TodoMe.TestHelpers.MemexSeeder do
  @moduledoc """
  A deterministic TODO fixture for the spex.

  The fixture is chosen so that every feature under test has something to
  find: each canonical status, an overdue TODO, one due later this week, three
  priority bands, a description worth searching, and a TODO with no priority
  at all. A fixture of "Test TODO 1..3" makes filters and the board
  untestable.

  **It seeds through the stores, not through the memex facade.** The boundary
  will not let test helpers reach `TodoMe.Memex` — that is the store line, and
  it holds for tests too. Seeding through `TodoStore` is also better: the
  fixture arrives by the same path the application uses, so a broken write
  path fails here rather than looking like a broken assertion later.

  `reset!/0` works against the *running* application, because `mix spex`
  starts the app before any `setup_all` runs. Pass 1's version only deleted
  files when no store was running, which meant it never ran at all.
  """

  alias TodoMe.RadixCache.{TodoStore, ViewStore}

  @seeds [
    %{
      title: "Water the plants",
      description: "the fern by the window is looking sorry for itself",
      priority: 1,
      status: "in_progress"
    },
    %{title: "Fix the leaking tap", description: "kitchen", priority: 2, due: -3},
    %{title: "Write TodoMe spex", description: "drive the UI, assert the store", priority: 3},
    %{
      title: "Read Widgex guide",
      description: "frames and splits",
      priority: 8,
      status: "blocked"
    },
    %{title: "Shipped it", description: "done and dusted", priority: 1, status: "done"},
    %{title: "Old idea", description: "no priority, needs triage"},
    %{title: "Cancelled thing", description: "not happening", priority: 5, status: "cancelled"},
    %{title: "Pay the electricity bill", description: "before the reminder", priority: 2, due: 5},
    %{
      title: "Plan the cobalt expedition",
      description: "a distinctive phrase to search for",
      priority: 13
    }
  ]

  @doc "Every title in the fixture."
  def titles, do: Enum.map(@seeds, & &1.title)

  @doc "The fixture entry for a title, so a spex can assert against its own data."
  def seed!(title) do
    Enum.find(@seeds, &(&1.title == title)) ||
      raise "no fixture entry titled #{inspect(title)}"
  end

  @doc "Deletes every TODO, re-seeds, and leaves the stores settled."
  def reset! do
    await_store!()
    delete_all()
    seed()
    reset_view()
    :ok
  end

  @doc "Seeds whatever is missing, without deleting anything."
  def ensure_seeded! do
    await_store!()
    seed()
    :ok
  end

  @doc """
  Adds `count` filler TODOs on top of the named fixture.

  The named fixture is nine TODOs, which fits any viewport — so every bug that
  only appears once the list is longer than the pane (scrolling, windowing,
  hit-testing against a scroll offset) is invisible to a spex that uses it
  alone. Filler titles are zero-padded so lexical order is numeric order, and
  carry a priority below every named seed so a priority sort puts the whole
  block after them and the interesting rows stay findable.
  """
  def seed_bulk!(count) when is_integer(count) and count > 0 do
    await_store!()
    existing = MapSet.new(TodoStore.sync().all, & &1.title)

    Enum.each(1..count, fn n ->
      title = bulk_title(n)

      unless MapSet.member?(existing, title) do
        TodoStore.create_todo(%{
          title: title,
          description: "filler row #{n}",
          priority: 1
        })
      end
    end)

    TodoStore.sync()
    :ok
  end

  @doc "The title of filler row `n` — `\"Bulk row 007\"`."
  def bulk_title(n) when is_integer(n) and n > 0 do
    "Bulk row " <> String.pad_leading(to_string(n), 3, "0")
  end

  @doc "Deletes everything, seeds the named fixture, then adds `count` filler rows."
  def reset_with_bulk!(count) when is_integer(count) and count > 0 do
    reset!()
    seed_bulk!(count)
    reset_view()
    :ok
  end

  @doc """
  Returns the app to a known view: list mode, nothing open, no overlay.

  Spex reset through the stores rather than by clicking: a reset that depends
  on the UI working cannot be trusted to run before a test of that UI.
  """
  def reset_view do
    ViewStore.close_dialog()
    ViewStore.close_details()
    ViewStore.show_list()
    ViewStore.set_focus(:list)
    ViewStore.clear_status()
    TodoStore.set_filter(:all)
    TodoStore.set_search("")
    TodoStore.set_sort(:title_asc)
    TodoStore.set_cursor(nil)
    ViewStore.sync()
    TodoStore.sync()
    :ok
  end

  # The store polls for memelex readiness and refreshes when it arrives, so a
  # store that has produced a snapshot with no error is a store that can write.
  defp await_store!(timeout_ms \\ 30_000) do
    deadline = System.monotonic_time(:millisecond) + timeout_ms
    do_await(deadline)
  end

  defp do_await(deadline) do
    snapshot = TodoStore.sync()

    cond do
      snapshot.all != [] ->
        :ok

      probe_write() ->
        :ok

      System.monotonic_time(:millisecond) >= deadline ->
        raise "TodoStore never became writable — is the memex configured?"

      true ->
        Process.sleep(200)
        do_await(deadline)
    end
  end

  defp probe_write do
    title = "__seeder probe__"
    TodoStore.create_todo(%{title: title})
    snapshot = TodoStore.sync()

    case Enum.find(snapshot.all, &(&1.title == title)) do
      nil ->
        false

      probe ->
        TodoStore.delete_todo(probe.uuid)
        TodoStore.sync()
        true
    end
  end

  defp delete_all do
    Enum.each(TodoStore.sync().all, &TodoStore.delete_todo(&1.uuid))
    TodoStore.sync()
  end

  defp seed do
    existing = MapSet.new(TodoStore.sync().all, & &1.title)

    Enum.each(@seeds, fn seed ->
      unless MapSet.member?(existing, seed.title) do
        TodoStore.create_todo(attrs_for(seed))
      end
    end)

    TodoStore.sync()
  end

  defp attrs_for(seed) do
    attrs = %{
      title: seed.title,
      description: Map.get(seed, :description, ""),
      priority: Map.get(seed, :priority),
      status: Map.get(seed, :status)
    }

    case Map.get(seed, :due) do
      nil -> attrs
      offset -> Map.put(attrs, :due_date, Date.add(Date.utc_today(), offset))
    end
  end
end
