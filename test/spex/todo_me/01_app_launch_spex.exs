defmodule TodoMe.AppLaunchSpex do
  @moduledoc "The window comes up, shows the seeded collection, and says how many."
  use SexySpex

  alias ScenicMcp.Query
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(2_000)
    AppReset.reset!()
    :ok
  end

  spex "App launch", description: "TodoMe renders its seeded list", tags: [:launch] do
    scenario "the list view is showing" do
      then_ "the title and seeded TODOs are on screen" do
        assert Query.text_visible?("My TODOs")
        assert Query.text_visible?("Water the plants")
        assert Query.text_visible?("Plan the cobalt expedition")
        :ok
      end

      then_ "the status bar counts what the store holds" do
        todos = AppReset.todos()
        assert length(todos.all) == length(MemexSeeder.titles())
        assert Query.text_visible?("#{length(todos.visible)} of #{length(todos.all)} TODOs")
        :ok
      end

      then_ "the keyboard hints are offered rather than hidden" do
        assert Query.text_visible?("j/k move")
        :ok
      end
    end
  end
end
