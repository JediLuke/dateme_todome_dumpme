defmodule TodoMe.AppLaunchSpex do
  use SexySpex
  alias ScenicMcp.Query

  setup_all do
    TodoMe.TestHelpers.MemexSeeder.reset!()
    {:ok, _} = Application.ensure_all_started(:todo_me)
    TodoMe.TestHelpers.MemexSeeder.ensure_seeded!()
    Process.sleep(2_000)
    :ok
  end

  spex "App launch", description: "TodoMe renders its seeded list", tags: [:app_launch] do
    scenario "window renders the list" do
      given_("the app started with a seeded memex", context, do: {:ok, context})

      then_ "title and seeded TODO are visible" do
        assert Query.text_visible?("My TODOs")
        assert Query.text_visible?("Water the plants")
        :ok
      end
    end
  end
end
