defmodule TodoMe.AppLaunchSpex do
  @moduledoc "The window comes up, shows the seeded collection, and says how many."
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(2_000)
    AppReset.reset!()
    :ok
  end

  spex "App launch", description: "TodoMe renders its seeded list", tags: [:launch] do
    scenario "the list view is showing" do
      then_ "the band and seeded TODOs are on screen, with no title bar above the band" do
        assert AppReset.wait_for_text?("+ New TODO")
        assert AppReset.wait_for_no_text?("My TODOs"), "the title bar is drawn (T-95 part 2)"
        assert AppReset.wait_for_text?("Water the plants")
        assert AppReset.wait_for_text?("Plan the cobalt expedition")
        :ok
      end

      then_ "the status bar counts what the store holds" do
        todos = AppReset.todos()
        assert length(todos.all) == length(MemexSeeder.titles())
        assert AppReset.wait_for_text?("#{length(todos.visible)} of #{length(todos.all)} TODOs")
        :ok
      end

      # T-98: the key hints went from the status bar; help says the keys.
      then_ "the status bar draws no key hints" do
        assert AppReset.key_hints() == [], "key hints drawn: #{inspect(AppReset.key_hints())}"
        :ok
      end
    end
  end
end
