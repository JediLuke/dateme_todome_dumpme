defmodule TodoMe.StoredHistoryWithArraysSpex do
  @moduledoc """
  A history entry carrying a JSON array is drawn, and the pane opens.

  From QA B-458 (shift 20261019-075001): Memelex stores a TODO's history as
  JSON and hands back whatever another client wrote there. An entry with an
  array in it (a diff, say: `"changes": [{"field": "title"}]`) made
  `History.entries/1` raise, `to_string/1` refusing a list that isn't
  chardata, and the details pane died rendering it. A stored newline was
  drawn as a second line over the entry below.

  The history is written with the memex's own sqlite file opened as another
  program would, and put back afterwards.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  defp with_db(fun) do
    %{memex_directory: dir} = Application.fetch_env!(:memelex, :environment)
    {:ok, db} = Exqlite.Sqlite3.open(Path.join(dir, "wiki.db"))

    try do
      fun.(db)
    after
      Exqlite.Sqlite3.close(db)
    end
  end

  defp stored_history(uuid) do
    with_db(fn db ->
      {:ok, statement} =
        Exqlite.Sqlite3.prepare(db, "SELECT history FROM tidbits WHERE uuid = ?1")

      :ok = Exqlite.Sqlite3.bind(statement, [uuid])
      {:row, [history]} = Exqlite.Sqlite3.step(db, statement)
      :ok = Exqlite.Sqlite3.release(db, statement)
      history
    end)
  end

  defp put_history_raw!(uuid, json) do
    with_db(fn db ->
      {:ok, statement} =
        Exqlite.Sqlite3.prepare(db, "UPDATE tidbits SET history = ?1 WHERE uuid = ?2")

      :ok = Exqlite.Sqlite3.bind(statement, [json, uuid])
      :done = Exqlite.Sqlite3.step(db, statement)
      :ok = Exqlite.Sqlite3.release(db, statement)
    end)
  end

  spex "History entries another client wrote",
    description: "an entry holding a JSON array is shown, and the pane still opens",
    tags: [:storage, :details] do
    scenario "another program stores a diff and a two-line entry in Old idea's history" do
      given_ "the fixture, with three history entries written straight to storage", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?("Old idea")
        uuid = AppReset.todo!("Old idea").uuid
        original = stored_history(uuid)
        on_exit(fn -> put_history_raw!(uuid, original) end)

        put_history_raw!(
          uuid,
          Jason.encode!([
            %{"timestamp" => "2026-10-17T09:00:00Z", "log" => "Synced by another app"},
            %{"timestamp" => "2026-10-18T09:00:00Z", "changes" => [%{"field" => "title"}]},
            %{"timestamp" => "2026-10-18T10:00:00Z", "log" => "Merged by\nanother app"}
          ])
        )

        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the store reads the memex again and a press on the row opens it", context do
        TodoStore.refresh()

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.uuid and length(&1.history) == 3))
               end),
               "the store never read the new history"

        Process.sleep(300)
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.uuid)), "the row did not open"
        {:ok, context}
      end

      then_ "the pane's History draws all three, each on one line", context do
        assert AppReset.wait_for_text_matching?(~r/Synced by another app/, 5_000),
               "the plain entry was never drawn: the pane did not render its History"

        assert AppReset.wait_for_text_matching?(~r/changes: .*title/),
               "the entry with an array was not drawn as text"

        assert AppReset.wait_for_text_matching?(~r/Merged by another app/),
               "the two-line entry was not drawn as one line"

        {:ok, context}
      end
    end
  end
end
