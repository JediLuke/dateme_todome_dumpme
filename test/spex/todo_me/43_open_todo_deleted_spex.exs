defmodule TodoMe.OpenTodoDeletedSpex do
  @moduledoc """
  A TODO deleted behind an open details pane says so, and the pane can still
  be closed with the mouse.

  From QA B-040 (shift 20261013-123001): "This TODO is no longer here" was
  drawn with no × at all, so a mouse user could only leave it by opening
  another TODO.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "The open TODO deleted elsewhere",
    description: "the pane explains, and its × closes it",
    tags: [:details, :delete] do
    scenario "another client deletes the TODO that is open" do
      when_ "a TODO is open and is deleted behind the UI", context do
        MemexSeeder.reset!()
        AppReset.reset_view!()
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        Process.sleep(400)
        uuid = MemexSeeder.delete_elsewhere!("Old idea")
        {:ok, Map.put(context, :uuid, uuid)}
      end

      then_ "the pane says it has gone and is still open", context do
        assert AppReset.wait_for_text?("This TODO is no longer here")
        assert AppReset.view().selected_uuid == context.uuid
        {:ok, context}
      end

      when_ "its × is clicked", context do
        Probes.click_element("close_details")
        {:ok, context}
      end

      then_ "the pane closes", context do
        assert AppReset.wait_for_view(fn view -> is_nil(view.selected_uuid) end),
               "the × did not close the pane (is it drawn at all?)"

        {:ok, context}
      end
    end
  end
end
