defmodule TodoMe.EditDescriptionSpex do
  use SexySpex
  alias ScenicMcp.Query

  spex "Edit description", description: "The app remains ready for editing", tags: [:edit] do
    scenario "app is live" do
      then_ "title remains visible" do
        assert Query.text_visible?("My TODOs")
        :ok
      end
    end
  end
end
