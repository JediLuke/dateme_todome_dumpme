defmodule TodoMe.HistoryRenameNamesBothSpex do
  @moduledoc """
  A History line names both titles of a rename, however long the old one
  (QA B-361).

  The line was ellipsised as a whole at the pane's edge (B-084), so a long
  old title filled it and the new title, the part that says what happened,
  was never drawn. Each quoted title is shortened instead, longest first.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @title "Old idea"
  @long String.duplicate("Supercalifragilistic", 10)

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "A rename's History line",
    description: "a rename from a long title still shows the new title",
    tags: [:details, :history] do
    scenario "a TODO renamed from a 200-character title to a short one" do
      given_ "Old idea is retitled with a 200-character word", context do
        AppReset.click_todo!(@title)
        Process.sleep(600)
        Keyboard.type("e")
        Process.sleep(600)
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.type(@long)
        Process.sleep(200)
        Keyboard.chord(:key_s, [:ctrl])

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @long))
               end),
               "the long title was not saved"

        {:ok, context}
      end

      when_ "it is renamed to a short title", context do
        Process.sleep(400)
        Keyboard.type("e")
        Process.sleep(600)
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.type("Short new name")
        Process.sleep(200)
        Keyboard.chord(:key_s, [:ctrl])

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Short new name"))
               end),
               "the short title was not saved"

        {:ok, context}
      end

      then_ "its History line ends with the new title", context do
        assert AppReset.wait_for_text_matching?(~r/Renamed from ".*" to "Short new name"$/),
               "no History line names the new title: " <>
                 inspect(Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ "Renamed")))

        {:ok, context}
      end
    end
  end
end
