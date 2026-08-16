defmodule TodoMe.DetailsSpex do
  use SexySpex
  alias ScenicMcp.Query

  spex "TODO details", description: "Seeded cards are available for details", tags: [:details] do
    scenario "seeded card is visible" do
      then_ "a known TODO is rendered" do
        assert Query.text_visible?("Water the plants")
        :ok
      end
    end
  end
end
