defmodule TodoMe.HistorySpex do
  @moduledoc """
  QA B-048 (Q-011): every write TodoMe makes records a history entry, and the
  details pane's History timeline shows them, newest first.

  Memelex appends history only when asked (`My.TODOs.log/2`), so before this
  the timeline said "nothing recorded yet" for every TODO edited in TodoMe.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "History", description: "TodoMe's edits land in the timeline", tags: [:history] do
    scenario "a status change and then a priority change, newest first" do
      given_ "an open TODO whose only history is its creation", context do
        AppReset.reset!()
        todo = AppReset.todo!("Old idea")
        # The fixture is seeded through TodoMe's own create, which logs it.
        assert history_logs(todo) == ["Created"]
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_text?("History")
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "In progress is chosen from Status", context do
        # Untriaged, In progress, Blocked, Done, Cancelled
        AppReset.choose_option!(:status_select, 1)
        {:ok, context}
      end

      then_ "storage records the status change", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))

                 todo && todo.status == "in_progress" &&
                   Enum.any?(history_logs(todo), &(&1 =~ "Status" and &1 =~ "In progress"))
               end),
               "no history entry for the status change"

        {:ok, context}
      end

      when_ "a priority is chosen", context do
        AppReset.choose_option!(:priority_select, 1)
        {:ok, context}
      end

      then_ "storage records it after the status entry", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 logs = todo && history_logs(todo)

                 is_list(logs) and length(logs) == 3 and
                   Enum.at(logs, 1) =~ "Status" and Enum.at(logs, 2) =~ "Priority"
               end),
               "history is #{inspect(history_logs(AppReset.todo!("Old idea")))}"

        {:ok, context}
      end

      then_ "the pane's timeline shows both, the priority change on top", context do
        assert AppReset.wait_for_text?("Priority: ")

        texts = ScenicMcp.Query.rendered_text_list()
        history = Enum.find_index(texts, &(&1 == "History"))
        priority = Enum.find_index(texts, &(&1 =~ ~r/^\d{4}-\d\d-\d\d \d\d:\d\d  Priority/))
        status = Enum.find_index(texts, &(&1 =~ ~r/^\d{4}-\d\d-\d\d \d\d:\d\d  Status/))
        created = Enum.find_index(texts, &(&1 =~ ~r/^\d{4}-\d\d-\d\d \d\d:\d\d  Created/))

        assert history && priority && status && created,
               "timeline lines missing: #{inspect(Enum.drop(texts, history || 0))}"

        assert history < priority and priority < status and status < created,
               "the timeline is not newest first: #{inspect(Enum.drop(texts, history))}"

        {:ok, context}
      end
    end

    # QA B-084: a long line was cut at a fixed 60 characters, mid-word and
    # with no "…", while the pane had room for twice that.
    scenario "a long rename fills the pane's width and ends in an ellipsis" do
      given_ "an open TODO", context do
        AppReset.reset!()
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_text?("History")
        {:ok, context}
      end

      when_ "its title is made long in the editor and saved", context do
        Keyboard.chord(:key_e)
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        # Long enough that "Renamed from … to …" is wider than the pane.
        Keyboard.type(
          " that we keep meaning to get round to, one of these weekends," <>
            " when the garden is done and the gutters are clear"
        )

        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the timeline's rename line is shortened with a \"…\", not cut", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title =~ "the gutters are clear"))
               end)

        assert AppReset.wait_for_text?("Renamed from")
        line = timeline_line("Renamed from")

        # Since QA B-361 the long title is shortened inside its quotes.
        assert String.ends_with?(line, ["…", "…\""]) and String.length(line) > 61,
               "the rename line is #{inspect(line)}"

        {:ok, context}
      end
    end

    # QA B-158: the timeline shows four entries and a muted "+ N earlier"
    # that could not be pressed, so nothing could ever show the older ones.
    scenario "\"+ N earlier\" pages back past the four newest, and \"N newer\" returns" do
      given_ "an open TODO with five history entries", context do
        AppReset.reset!()
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_text?("History")

        # Untriaged → In progress → Blocked → Done → Cancelled.
        for _ <- 1..4 do
          Keyboard.type(">")
          Process.sleep(150)
        end

        assert AppReset.wait_for_todos(fn todos ->
                 length(history_logs(Enum.find(todos.all, &(&1.title == "Old idea")))) == 5
               end),
               "history is #{inspect(history_logs(AppReset.todo!("Old idea")))}"

        assert AppReset.wait_for_text?("+ 1 earlier")
        assert timeline_line("Status: Done → Cancelled")
        refute timeline_line("Created")
        {:ok, context}
      end

      when_ "\"+ 1 earlier\" is pressed", context do
        AppReset.click_element_at!(:history_earlier)
        {:ok, context}
      end

      then_ "the oldest page shows, still four entries, and the newest has paged away", context do
        assert AppReset.wait_for_text?("1 newer")
        assert timeline_line("Created")
        refute timeline_line("Status: Done → Cancelled")
        {:ok, context}
      end

      when_ "\"1 newer\" is pressed", context do
        Process.sleep(600)
        AppReset.click_element_at!(:history_newer)
        {:ok, context}
      end

      then_ "the four newest are back", context do
        assert AppReset.wait_for_text?("+ 1 earlier")
        assert timeline_line("Status: Done → Cancelled")
        refute timeline_line("Created")
        {:ok, context}
      end

      when_ "paged back again, `<` makes a sixth entry", context do
        Process.sleep(600)
        AppReset.click_element_at!(:history_earlier)
        assert AppReset.wait_for_text?("1 newer")
        Keyboard.type("<")
        {:ok, context}
      end

      then_ "the timeline returns to the newest page, the new entry on top", context do
        assert AppReset.wait_for_todos(fn todos ->
                 length(history_logs(Enum.find(todos.all, &(&1.title == "Old idea")))) == 6
               end)

        assert AppReset.wait_for_text?("+ 2 earlier")
        assert timeline_line("Status: Cancelled → Done")
        refute "1 newer" in ScenicMcp.Query.rendered_text_list()
        {:ok, context}
      end
    end
  end

  defp timeline_line(prefix) do
    Enum.find(
      ScenicMcp.Query.rendered_text_list(),
      &(&1 =~ ~r/^\d{4}-\d\d-\d\d \d\d:\d\d  #{prefix}/)
    )
  end

  defp history_logs(todo) do
    todo.history
    |> List.wrap()
    |> Enum.map(fn
      entry when is_map(entry) -> Map.get(entry, :log) || Map.get(entry, "log") || ""
      entry -> to_string(entry)
    end)
  end
end
