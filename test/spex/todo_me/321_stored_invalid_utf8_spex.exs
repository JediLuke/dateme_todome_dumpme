defmodule TodoMe.StoredInvalidUtf8Spex do
  @moduledoc """
  A title stored as bytes that aren't UTF-8 draws, and the list lives on.

  From QA B-446 (shift 20261019-041001): Memelex refuses such a write, but
  a program writing the memex's sqlite file directly (or a damaged file)
  can leave one. The list pane died measuring the title
  (`UnicodeConversionError` in `FontMetrics`), restarted on the same
  snapshot and died again until the window closed. The stray byte is read
  as Latin-1, as a paste is (B-445).

  The title is written with the memex's own sqlite file opened as another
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

  # `hex` is the title's bytes in hex; sqlite stores the blob as TEXT as is.
  defp retitle_raw!(uuid, hex) do
    %{memex_directory: dir} = Application.fetch_env!(:memelex, :environment)
    {:ok, db} = Exqlite.Sqlite3.open(Path.join(dir, "wiki.db"))

    :ok =
      Exqlite.Sqlite3.execute(
        db,
        "UPDATE tidbits SET title = CAST(x'#{hex}' AS TEXT) WHERE uuid = '#{uuid}'"
      )

    Exqlite.Sqlite3.close(db)
  end

  spex "Invalid UTF-8 in storage",
    description: "a stored title that isn't UTF-8 is drawn, read as Latin-1",
    tags: [:storage] do
    scenario "another program stores a Latin-1 title" do
      given_ "the fixture, with Old idea's title rewritten as Latin-1 bytes", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?("Old idea")
        uuid = AppReset.todo!("Old idea").uuid
        # "Old ideaé", with é as the single Latin-1 byte E9.
        retitle_raw!(uuid, "4f6c642069646561e9")
        on_exit(fn -> retitle_raw!(uuid, Base.encode16("Old idea")) end)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the store reads the memex again", context do
        TodoStore.refresh()
        {:ok, context}
      end

      then_ "the title is \"Old ideaé\", drawn, and a press on its row opens it", context do
        titled? =
          AppReset.wait_for_todos(fn todos ->
            Enum.any?(todos.all, &(&1.uuid == context.uuid and &1.title == "Old ideaé"))
          end)

        if not titled? do
          todo = Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid))
          flunk("the title is #{inspect(todo && todo.title)}")
        end

        assert AppReset.wait_for_text?("Old ideaé")
        Process.sleep(300)
        AppReset.click_todo!("Old ideaé")

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.uuid)),
               "the row did not open"

        {:ok, context}
      end
    end
  end
end
