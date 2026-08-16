defmodule TodoMe.FilterSortSpex do
  use SexySpex
  alias ScenicMcp.Query

  spex "Filter and sort controls",
    description: "The query controls are rendered",
    tags: [:filter_sort] do
    scenario "tools are available" do
      then_ "filter, sort, and creation controls are visible" do
        assert Query.text_visible?("Top priority")
        assert Query.text_visible?("Default")
        assert Query.text_visible?("New TODO")
        :ok
      end
    end
  end
end
