defmodule TodoMe.CreateTodoSpex do
  use SexySpex
  alias ScenicMcp.Query

  spex "Create TODO", description: "Creation affordance is visible", tags: [:create] do
    scenario "new TODO control is rendered" do
      then_ "the action is visible" do
        assert Query.text_visible?("New TODO")
        :ok
      end
    end
  end
end
