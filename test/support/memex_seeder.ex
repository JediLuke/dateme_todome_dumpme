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
  alias TodoMe.TestHelpers.StoreDrain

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

  @doc """
  Deletes a TODO the way another memex client would: behind the UI, with no
  dialog and no `close_details`, so an open details pane is left showing a
  TODO that has gone (QA B-040). Memelex doesn't announce a sqlite delete
  (QA B-041, upstream), so this goes through the store, which publishes it.
  """
  def delete_elsewhere!(title) do
    todo =
      Enum.find(TodoStore.sync().all, &(&1.title == title)) ||
        raise "no TODO titled #{inspect(title)}"

    TodoStore.delete_todo(todo.uuid)
    TodoStore.sync()
    todo.uuid
  end

  @doc """
  Writes `count` TODOs titled "`prefix` 0001"… straight into the memex, as
  another client would, and waits until the store holds them all (QA
  B-368). Far faster than `seed_bulk!/1`, whose every create is a store
  write with its own reload; `delete_prefixed_as_another_client!/1` takes
  them away again as fast.
  """
  def write_many_as_another_client!(count, prefix) when is_integer(count) and count > 0 do
    await_store!()
    before = length(TodoStore.sync().all)

    for n <- 1..count do
      title = prefix <> " " <> String.pad_leading(Integer.to_string(n), 4, "0")
      Memelex.My.Wiki.new(%{title: title, data: "filler #{n}", tags: ["#TODO"]})
    end

    wait_for_count!(before + count)
  end

  @doc """
  Deletes every TODO whose title starts with `prefix` straight through
  Memelex, then has the store reload once. Memelex doesn't announce a
  sqlite delete (QA B-041), so the one `refresh/0` is what the store hears.
  """
  def delete_prefixed_as_another_client!(prefix) do
    all = TodoStore.sync().all
    doomed = Enum.filter(all, &String.starts_with?(&1.title || "", prefix))
    Enum.each(doomed, &Memelex.My.Wiki.delete/1)
    TodoStore.refresh()
    wait_for_count!(length(all) - length(doomed))
  end

  @doc """
  A TODO's tidbit as stored, deleted or not, read straight through Memelex
  as another client would. The store drops a deleted TODO from `all`, so
  this is how a test sees what was written to one after it went (QA B-397).
  """
  def stored_as_another_client!(uuid) when is_binary(uuid),
    do: Memelex.My.Wiki.get!(%{uuid: uuid})

  @doc """
  Holds the memex's sqlite write lock as another program would (`BEGIN
  EXCLUSIVE` on its own connection) until the returned function is called.
  Every write meanwhile waits out the busy timeout and fails "Database busy"
  (QA B-435). Reads still work: the memex is in WAL mode.
  """
  def hold_write_lock_as_another_client! do
    %{memex_directory: dir} = Application.fetch_env!(:memelex, :environment)
    parent = self()

    holder =
      spawn(fn ->
        {:ok, db} = Exqlite.Sqlite3.open(Path.join(dir, "wiki.db"))
        :ok = Exqlite.Sqlite3.execute(db, "BEGIN EXCLUSIVE")
        send(parent, {:write_lock_held, self()})

        receive do
          :release -> :ok
        after
          30_000 -> :ok
        end

        Exqlite.Sqlite3.execute(db, "ROLLBACK")
        Exqlite.Sqlite3.close(db)
        send(parent, {:write_lock_released, self()})
      end)

    receive do
      {:write_lock_held, ^holder} -> :ok
    after
      5_000 -> raise "could not take the memex write lock"
    end

    fn ->
      send(holder, :release)

      receive do
        {:write_lock_released, ^holder} -> :ok
      after
        5_000 -> raise "the memex write lock was not released"
      end
    end
  end

  defp wait_for_count!(count) do
    Enum.find(1..300, fn _try ->
      length(GenServer.call(TodoStore, :sync, 30_000).all) == count ||
        (Process.sleep(100) && false)
    end) || raise "the store never reached #{count} TODOs"

    :ok
  end

  @doc """
  A tidbit that isn't a TODO, written through Memelex as another memex
  client would, for a description to link to (QA B-075). The store holds
  TODOs only, so it never reaches the list. Returns its uuid.
  """
  def plant_note!(title) do
    %Memelex.TidBit{uuid: uuid} = Memelex.My.Wiki.new(%{title: title, data: "not a TODO"})
    uuid
  end

  @doc """
  Rewrites a TODO's description and labels through Memelex, as another
  client (an agent) would while TodoMe is open (QA B-127). Waits until the
  store has heard it.
  """
  def write_as_another_client!(title, description, labels) do
    todo =
      Enum.find(TodoStore.sync().all, &(&1.title == title)) ||
        raise "no TODO titled #{inspect(title)}"

    system = Enum.filter(todo.tags, &(&1 in ["#TODO", "TODO"] or date_tag?(&1)))
    tags = system ++ labels
    {:ok, rewritten} = Memelex.My.Wiki.update(todo, %{data: description})
    Memelex.My.Wiki.update(rewritten, %{replace_tags: tags})

    heard? = fn ->
      Enum.any?(TodoStore.sync().all, fn tidbit ->
        tidbit.uuid == todo.uuid and tidbit.data == description and
          Enum.all?(labels, &(&1 in tidbit.tags))
      end)
    end

    Enum.find(1..30, fn _try -> heard?.() || (Process.sleep(100) && false) end) ||
      raise "the store never heard the other client's write"

    :ok
  end

  @doc """
  Renames the TODO titled `title` the way another memex client would
  (QA B-130), then waits until the store has heard it.
  """
  def rename_as_another_client!(title, new_title) do
    todo =
      Enum.find(TodoStore.sync().all, &(&1.title == title)) ||
        raise "no TODO titled #{inspect(title)}"

    {:ok, _renamed} = Memelex.My.Wiki.update(todo, %{title: new_title})

    heard? = fn ->
      Enum.any?(TodoStore.sync().all, &(&1.uuid == todo.uuid and &1.title == new_title))
    end

    Enum.find(1..30, fn _try -> heard?.() || (Process.sleep(100) && false) end) ||
      raise "the store never heard the other client's rename"

    :ok
  end

  @doc """
  Empties the title of the TODO titled `title` the way another memex client
  can (Memelex takes `""`; TodoMe reads it back as `nil`), then waits until
  the store has heard it (QA B-295).
  """
  def untitle_as_another_client!(title) do
    todo =
      Enum.find(TodoStore.sync().all, &(&1.title == title)) ||
        raise "no TODO titled #{inspect(title)}"

    {:ok, _untitled} = Memelex.My.Wiki.update(todo, %{title: ""})

    heard? = fn ->
      Enum.any?(TodoStore.sync().all, &(&1.uuid == todo.uuid and &1.title in [nil, ""]))
    end

    Enum.find(1..30, fn _try -> heard?.() || (Process.sleep(100) && false) end) ||
      raise "the store never heard the other client's rename"

    :ok
  end

  @doc """
  Writes `priority` on the TODO titled `title` the way another memex client
  would, ladder or not — flamelex's ran to 610 (QA B-134) — then waits until
  the store has heard it.
  """
  def set_priority_as_another_client!(title, priority) when is_integer(priority) do
    todo =
      Enum.find(TodoStore.sync().all, &(&1.title == title)) ||
        raise "no TODO titled #{inspect(title)}"

    {:ok, _written} = Memelex.My.Wiki.update(todo, %{merge_meta: %{"priority" => priority}})

    heard? = fn ->
      Enum.any?(TodoStore.sync().all, fn tidbit ->
        tidbit.uuid == todo.uuid and
          match?([%{"priority" => ^priority} | _rest], List.wrap(tidbit.meta))
      end)
    end

    Enum.find(1..30, fn _try -> heard?.() || (Process.sleep(100) && false) end) ||
      raise "the store never heard the other client's priority"

    :ok
  end

  @doc """
  Makes `title` wait on `blocker_title` the way another memex client could,
  through Memelex and past TodoMe's loop check, so a test can store the
  loop of waits the app itself refuses (QA B-275 piece 5b). Waits until the
  store has heard it.
  """
  def add_blocker_as_another_client!(title, blocker_title) do
    [todo, blocker] =
      for t <- [title, blocker_title] do
        Enum.find(TodoStore.sync().all, &(&1.title == t)) || raise "no TODO titled #{inspect(t)}"
      end

    link = %{uuid: blocker.uuid, kind: "blocked_by"}
    {:ok, _written} = Memelex.My.Wiki.update(todo, %{links: (todo.links || []) ++ [link]})

    heard? = fn ->
      Enum.any?(TodoStore.sync().all, fn tidbit ->
        tidbit.uuid == todo.uuid and
          Enum.any?(
            tidbit.links || [],
            &(&1.uuid == blocker.uuid and to_string(&1.kind) == "blocked_by")
          )
      end)
    end

    Enum.find(1..30, fn _try -> heard?.() || (Process.sleep(100) && false) end) ||
      raise "the store never heard the other client's link"

    :ok
  end

  @doc """
  Appends `line` to `title`'s history the way another client, or an older
  TodoMe, wrote it: before QA B-379 a move away from a deleted parent
  named that parent by its bare uuid. Waits until the store has heard it.
  """
  def append_history_as_another_client!(title, line) do
    todo =
      Enum.find(TodoStore.sync().all, &(&1.title == title)) ||
        raise "no TODO titled #{inspect(title)}"

    {:ok, _written} =
      todo
      |> Memelex.TidBit.modify(%{append_to_history: line})
      |> Memelex.My.Wiki.update(%{data: todo.data})

    heard? = fn ->
      Enum.any?(TodoStore.sync().all, fn tidbit ->
        tidbit.uuid == todo.uuid and
          Enum.any?(tidbit.history || [], &((&1[:log] || &1["log"]) == line))
      end)
    end

    Enum.find(1..30, fn _try -> heard?.() || (Process.sleep(100) && false) end) ||
      raise "the store never heard the other client's history line"

    :ok
  end

  @doc """
  Creates `child_title` as a subtask of `parent_title` the way another
  memex client would: one Memelex save with the typed `subtask_of` link
  (QA B-319). Waits until the store has heard it; returns the child's uuid.
  """
  def add_subtask_as_another_client!(parent_title, child_title) do
    parent =
      Enum.find(TodoStore.sync().all, &(&1.title == parent_title)) ||
        raise "no TODO titled #{inspect(parent_title)}"

    child =
      Memelex.My.Wiki.new(%{
        title: child_title,
        data: "",
        tags: ["#TODO"],
        links: [%{uuid: parent.uuid, kind: "subtask_of"}]
      })

    heard? = fn -> Enum.any?(TodoStore.sync().all, &(&1.uuid == child.uuid)) end

    Enum.find(1..30, fn _try -> heard?.() || (Process.sleep(100) && false) end) ||
      raise "the store never heard the other client's subtask"

    child.uuid
  end

  defp date_tag?(tag), do: Regex.match?(~r/^\d{4}-\d{2}-\d{2}$/, tag)

  @doc """
  Leaves a legacy `meta["status"]` on a TODO, as memelex's status-column
  migration did: it copied canonical values into the column and kept the
  meta key (QA B-050). Written through Memelex, as an old client would.
  """
  def plant_legacy_status!(title, status) do
    todo =
      Enum.find(TodoStore.sync().all, &(&1.title == title)) ||
        raise "no TODO titled #{inspect(title)}"

    Memelex.My.Wiki.update(todo, %{merge_meta: %{"status" => status}})

    planted? = fn ->
      Enum.any?(TodoStore.sync().all, fn tidbit ->
        tidbit.uuid == todo.uuid and match?([%{"status" => ^status} | _], tidbit.meta)
      end)
    end

    Enum.find(1..30, fn _try -> planted?.() || (Process.sleep(100) && false) end) ||
      raise "the legacy status on #{inspect(title)} never reached the store"

    todo.uuid
  end

  @doc """
  Makes `child_title` a subtask of `parent_title` the way TodoMe did before
  B-076: `meta["parent_uuid"]` only, plus (when `untyped_link?`) the
  kind-less link older memelex left behind. Written through Memelex, as an
  old client would; returns the child's uuid.
  """
  def plant_legacy_subtask!(child_title, parent_title, untyped_link? \\ false) do
    [child, parent] =
      for title <- [child_title, parent_title] do
        Enum.find(TodoStore.sync().all, &(&1.title == title)) ||
          raise "no TODO titled #{inspect(title)}"
      end

    {:ok, child} = Memelex.My.Wiki.update(child, %{merge_meta: %{"parent_uuid" => parent.uuid}})

    if untyped_link?,
      do: Memelex.My.Wiki.update(child, %{links: (child.links || []) ++ [%{uuid: parent.uuid}]})

    planted? = fn ->
      Enum.any?(TodoStore.sync().all, fn tidbit ->
        tidbit.uuid == child.uuid and
          match?([%{"parent_uuid" => _} | _], tidbit.meta) and
          (not untyped_link? or tidbit.links != [])
      end)
    end

    Enum.find(1..30, fn _try -> planted?.() || (Process.sleep(100) && false) end) ||
      raise "the legacy subtask #{inspect(child_title)} never reached the store"

    child.uuid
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

    settle()
    :ok
  end

  @doc """
  Adds `count` TODOs with no priority and no status — i.e. untriaged.

  `seed_bulk!/1` gives every row a priority so a priority sort has something
  to order, which makes its rows useless for the triage journey: the whole
  point there is a pile of things the `:needs_triage` filter can see. These
  carry neither priority nor status, so they are exactly what that filter
  selects, and their titles are distinct from the bulk rows so a spex can use
  both at once.
  """
  def seed_untriaged!(count) when is_integer(count) and count > 0 do
    await_store!()
    existing = MapSet.new(TodoStore.sync().all, & &1.title)

    Enum.each(1..count, fn n ->
      title = untriaged_title(n)

      unless MapSet.member?(existing, title) do
        TodoStore.create_todo(%{title: title, description: "untriaged row #{n}"})
      end
    end)

    settle()
    :ok
  end

  @doc "The title of untriaged row `n` — `\"Triage me 03\"`."
  def untriaged_title(n) when is_integer(n) and n > 0 do
    "Triage me " <> String.pad_leading(to_string(n), 2, "0")
  end

  @doc "Deletes everything, seeds the named fixture, then adds `count` untriaged rows."
  def reset_with_untriaged!(count) when is_integer(count) and count > 0 do
    reset!()
    seed_untriaged!(count)
    reset_view()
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
    ViewStore.discard_new_todo_draft()
    ViewStore.close_details()
    ViewStore.show_list()
    ViewStore.set_focus(:list)
    ViewStore.clear_status()
    TodoStore.set_time_zone(:system)
    # Night, which the night-pixel spex read: a Day left in the shared
    # settings file by a spex, a gate cut off or a look by hand would
    # otherwise draw every later one by day (U-160).
    ViewStore.set_theme(:night)
    TodoStore.set_filter(:all)
    TodoStore.set_search("")
    # The list pane's scroll is component-local, and it keeps the cursor's
    # row in view. Clearing a search with the cursor on a row near the end
    # (Esc does that, B-058) leaves the list scrolled there, and a `nil`
    # cursor alone doesn't move it back. Only a changed query takes the pane
    # back to its top. So the sort is changed and restored with the cursor
    # cleared in between, which a requery resolves to the first row, the one
    # at the top. Then the cursor is cleared for good.
    TodoStore.set_sort(:title_desc)
    TodoStore.set_cursor(nil)
    TodoStore.set_sort(:title_asc)
    TodoStore.set_cursor(nil)
    ViewStore.sync()
    settle()
    :ok
  end

  # The store polls for memelex readiness and refreshes when it arrives, so a
  # store that has produced a snapshot with no error is a store that can write.
  # A store still working through a burst of casts (a bulk seed's creates,
  # or the last spex's) answers `sync` late: GenServer's 5 s default failed
  # whole files in `setup_all` (QA B-141), and a fixed 60 s is no better a
  # guess. It is waited out for as long as the store keeps moving (T-68).
  defp settle, do: StoreDrain.await!(TodoStore, "the store's queued writes")

  defp await_store!(timeout_ms \\ 30_000) do
    deadline = System.monotonic_time(:millisecond) + timeout_ms
    do_await(deadline)
  end

  defp do_await(deadline) do
    snapshot = settle()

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

  # One delete per TODO, each reloading the collection: after a long list
  # that is tens of seconds, past `sync/0`'s 5 s (T-68). Wait them out; when
  # this returns the deleting is over.
  defp delete_all do
    Enum.each(settle().all, &TodoStore.delete_todo(&1.uuid))
    StoreDrain.await!(TodoStore, "the reset's deletes")
  end

  defp seed do
    existing = MapSet.new(settle().all, & &1.title)

    Enum.each(@seeds, fn seed ->
      unless MapSet.member?(existing, seed.title) do
        TodoStore.create_todo(attrs_for(seed))
      end
    end)

    StoreDrain.await!(TodoStore, "the fixture's creates")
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
      offset -> Map.put(attrs, :due_date, Date.add(TodoStore.today(), offset))
    end
  end
end
