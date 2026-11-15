defmodule TodoMe.HistoryLongLinkNoLoneEllipsisSpex do
  @moduledoc """
  A History line naming a linked TODO too long for the line ends at its
  shortened name's closing quote, not in a second, lone "…".

  From QA B-386 (shift 20261018-050001): a blocker titled with 300
  characters, picked in "+ blocked by…", was logged whole as
  `Blocked by: + "Plan the cobalt …Zebra end" (uuid)`, and drawn as
  `Blocked by: + "Plan the cobalt expedition…"…`. B-364 shortens the name
  until the line fits without its uuid, so the edge then cut the whole
  uuid to "…". Below its first 8 hex a uuid says nothing: the line drops it.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @waiting "Water the plants"
  @blocker "Plan the cobalt expedition"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    on_exit(fn -> AppReset.reset!() end)
    :ok
  end

  defp history_runs,
    do:
      Enum.filter(
        ScenicMcp.Query.rendered_text_list(),
        &String.contains?(&1, "Blocked by: + ")
      )

  spex "A History link line with a long name has no lone … after its quote",
    description: "the uuid an edge would cut to nothing is dropped, not drawn as …",
    tags: [:details, :history, :links] do
    scenario "a 300-character blocker picked in + blocked by…" do
      given_ "\"#{@blocker}\" renamed to 300 characters and \"#{@waiting}\" open", context do
        AppReset.reset!()
        long = @blocker <> " " <> String.duplicate("and haul the ropes ", 14) <> "Zebra end"
        MemexSeeder.rename_as_another_client!(@blocker, long)
        Process.sleep(300)
        AppReset.click_todo!(@waiting)
        uuid = AppReset.todo!(@waiting).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the pane did not open"
        assert AppReset.wait_for_on_screen?([:blocker_pick_field])
        {:ok, Map.merge(context, %{long: long, uuid: uuid})}
      end

      when_ "\"zebra\" is typed in + blocked by… and Enter picks it", context do
        AppReset.focus_field!(:blocker_pick_field)
        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick))
        Process.sleep(200)
        Keyboard.type("zebra")
        Process.sleep(400)
        Keyboard.chord(:key_enter)
        blocker = AppReset.todo!(context.long).uuid

        assert AppReset.wait_for_todos(fn _todos ->
                 links = AppReset.todo!(@waiting).links || []
                 Enum.any?(links, &(&1.uuid == blocker and to_string(&1.kind) == "blocked_by"))
               end),
               "the pick linked nothing"

        {:ok, context}
      end

      then_ "History draws the line ending at the name's closing quote", context do
        assert AppReset.wait_for_text_matching?(~r/Blocked by: \+ "Plan the cobalt/),
               "History has no Blocked by line: #{inspect(history_runs())}"

        Process.sleep(300)
        [line | _] = history_runs()

        refute line =~ ~r/"…$/u, "the line ends in a lone … after its quote: #{inspect(line)}"

        assert line =~ ~r/"$|\([0-9a-f]{8}/,
               "the line ends neither at its quote nor in a readable uuid: #{inspect(line)}"

        {:ok, context}
      end
    end
  end
end
