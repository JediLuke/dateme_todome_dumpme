defmodule TodoMe.TestHelpers.MemexCase do
  @moduledoc """
  An ExUnit case that boots TodoMe headless against a throwaway memex.

  Store behaviour cannot be tested purely — the point of a store is the
  process, the commit point and the retained snapshot — but it must not be
  tested against the developer's real memex either. Each module using this
  case gets its own directory under `tmp/`, and the application is started
  once for the module and stopped after it.

  Reads use `sync/0` or `wait_until/2` rather than `Scenic.PubSub.get/1`:
  `publish/2` is asynchronous, so an ETS read straight after a cast is a race
  (the flake documented in `DEEP_DIVE.md` section 1.3).
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      import TodoMe.TestHelpers.MemexCase

      alias TodoMe.RadixCache.{TodoStore, ViewStore}
    end
  end

  setup_all context do
    directory =
      Path.join(
        System.tmp_dir!(),
        "todome_case_#{:erlang.phash2(context.module)}_#{System.unique_integer([:positive])}"
      )

    previous = %{
      mode: Application.get_env(:todo_me, :runtime_mode),
      boot: Application.get_env(:todo_me, :boot_memelex?),
      environment: Application.get_env(:memelex, :environment)
    }

    File.mkdir_p!(directory)
    Application.put_env(:todo_me, :runtime_mode, :headless)
    Application.put_env(:todo_me, :boot_memelex?, true)

    Application.put_env(:memelex, :environment, %{
      name: "TodoMeCase",
      memex_directory: directory
    })

    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    # Wait through the store rather than the memex facade: test helpers live
    # outside the Memex boundary on purpose, and a store that answers is a
    # store whose memex is ready.
    await_store_ready!()

    on_exit(fn ->
      Application.stop(:todo_me)
      restore(:todo_me, :runtime_mode, previous.mode)
      restore(:todo_me, :boot_memelex?, previous.boot)
      restore(:memelex, :environment, previous.environment)
      File.rm_rf(directory)
    end)

    %{memex_directory: directory}
  end

  @doc """
  Waits until the store can write, which is also when its memex is ready.
  """
  def await_store_ready!(timeout_ms \\ 30_000) do
    wait_until(
      fn ->
        title = "__case probe #{System.unique_integer([:positive])}__"
        TodoMe.RadixCache.TodoStore.create_todo(%{title: title})
        snapshot = TodoMe.RadixCache.TodoStore.sync()

        case Enum.find(snapshot.all, &(&1.title == title)) do
          nil ->
            false

          probe ->
            TodoMe.RadixCache.TodoStore.delete_todo(probe.uuid)
            TodoMe.RadixCache.TodoStore.sync()
            true
        end
      end,
      timeout_ms
    )

    # A store can write before its own boot has run: `:initial_refresh` polls
    # the memex every 250 ms, and its once-per-boot subtask link migration
    # used to land inside whichever test ran first, migrating that test's
    # legacy children before it could (QA B-085). Past one poll, a `sync/0`
    # queues behind the boot's message.
    Process.sleep(300)
    TodoMe.RadixCache.TodoStore.sync()
    :ok
  end

  @doc """
  Creates a TODO and returns it, waiting until the store has it.

  Creation is a cast, so the test must wait for the store to have caught up
  rather than assume it.
  """
  def create_todo!(attrs) do
    title = Map.fetch!(attrs, :title)
    TodoMe.RadixCache.TodoStore.create_todo(attrs)

    wait_until(fn ->
      Enum.find(TodoMe.RadixCache.TodoStore.sync().all, &(&1.title == title))
    end)
  end

  @doc "Waits for `fun` to return something truthy, or fails the test."
  def wait_until(fun, timeout_ms \\ 2_000) do
    deadline = System.monotonic_time(:millisecond) + timeout_ms
    do_wait(fun, deadline)
  end

  defp do_wait(fun, deadline) do
    case fun.() do
      falsy when falsy in [nil, false] ->
        if System.monotonic_time(:millisecond) >= deadline do
          raise "condition never became true within the timeout"
        else
          Process.sleep(20)
          do_wait(fun, deadline)
        end

      value ->
        value
    end
  end

  @doc "Removes every TODO, so each test starts from a known collection."
  def clear_todos! do
    store = TodoMe.RadixCache.TodoStore
    Enum.each(store.sync().all, &store.delete_todo(&1.uuid))
    wait_until(fn -> store.sync().all == [] end)
    :ok
  end

  defp restore(app, key, nil), do: Application.delete_env(app, key)
  defp restore(app, key, value), do: Application.put_env(app, key, value)
end
