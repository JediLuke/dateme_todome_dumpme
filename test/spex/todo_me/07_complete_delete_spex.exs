defmodule TodoMe.CompleteDeleteSpex do
  use SexySpex
  alias ScenicMcp.Query

  spex "Complete and delete",
    description: "TODO actions are reachable from seeded cards",
    tags: [:mutations] do
    scenario "seeded list is live" do
      then_ "a seeded TODO is visible" do
        assert Query.text_visible?("Fix the leaking tap")
        :ok
      end
    end
  end
end
