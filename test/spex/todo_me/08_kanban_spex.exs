defmodule TodoMe.KanbanSpex do
  use SexySpex
  alias ScenicMcp.Query

  spex "Kanban", description: "Kanban toggle is present", tags: [:kanban] do
    scenario "toggle is visible" do
      then_ "Kanban can be selected" do
        assert Query.text_visible?("Kanban")
        :ok
      end
    end
  end
end
