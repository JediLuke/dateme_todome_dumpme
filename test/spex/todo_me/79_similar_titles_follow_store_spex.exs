defmodule TodoMe.SimilarTitlesFollowStoreSpex do
  @moduledoc """
  QA B-130 (shift 20261014-094001): the New TODO dialog's "Similar TODOs"
  column was computed only from keystrokes, and redrawn only when the set
  of TODOs it listed changed. Another client renaming a listed TODO left
  its old title (and status) in the column, even after more typing, while
  the list behind the dialog already showed the new one.

  The title is typed with real keys; the other client writes through
  Memelex while the dialog is open.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "Similar TODOs follow the store while the dialog is open",
    description: "a listed TODO renamed by another client shows its new title",
    tags: [:dialog, :similar, :memex] do
    scenario "another client renames a TODO the column is listing" do
      given_ "the dialog open, \"Water the\" typed, \"Water the plants\" listed", context do
        AppReset.reset_view!()
        Keyboard.type("n")

        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end),
               "n did not open the New TODO dialog"

        Process.sleep(500)
        Keyboard.type("Water the")
        assert AppReset.wait_for_text?("Water the plants"), "the similar title was not listed"
        {:ok, context}
      end

      when_ "another client renames it to \"Water the ferns\"", context do
        MemexSeeder.rename_as_another_client!("Water the plants", "Water the ferns")
        {:ok, context}
      end

      then_ "the column shows the new title, and no screen text keeps the old one", context do
        assert AppReset.wait_for_no_text?("Water the plants"),
               "the similar titles still show the old title \"Water the plants\""

        assert AppReset.view().dialog == :new_todo, "the dialog closed"
        {:ok, context}
      end

      and_ "a click on the row still opens that TODO", context do
        Probes.click_element("similar_todo_0")

        assert AppReset.wait_for_view(fn view ->
                 view.dialog == nil and view.selected_uuid != nil
               end),
               "the similar title did not open a TODO"

        opened = Enum.find(AppReset.todos().all, &(&1.uuid == AppReset.view().selected_uuid))
        assert opened, "the opened TODO is not in the store"
        assert opened.title == "Water the ferns", "opened #{inspect(opened.title)}"
        AppReset.reset_view!()
        MemexSeeder.reset!()
        {:ok, context}
      end
    end
  end
end
