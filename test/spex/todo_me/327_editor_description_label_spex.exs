defmodule TodoMe.EditorDescriptionLabelSpex do
  @moduledoc """
  The details editor labels its description box, as the viewer and the New
  TODO dialog do.

  The editor drew "Editing" over the title and "Tags" over the tag field,
  but nothing over the description: on a TODO with no description, Edit
  showed a large, empty, unnamed box (QA B-456, shift 20261019-072001).

  The viewer's graph is replaced by the editor's, and the parked New TODO
  dialog draws its own "Description", so the spex compares how many
  "Description" runs are drawn with the viewer up and with the editor up:
  the editor must draw one where the viewer did.
  """
  use SexySpex

  alias TodoMe.TestHelpers.AppReset

  @source "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp described do
    ScenicMcp.Query.rendered_text_list() |> Enum.count(&(&1 == "Description"))
  end

  spex "Editor description label",
    description: "the editor names its description box",
    tags: [:details, :editor] do
    scenario "Edit pressed on a TODO" do
      given_ "the TODO open in the viewer", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?(@source)
        Process.sleep(300)
        AppReset.click_todo!(@source)
        uuid = AppReset.todo!(@source).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@source)} did not open it"

        assert AppReset.wait_for_text?("History")
        Process.sleep(400)
        {:ok, Map.put(context, :viewer_count, described())}
      end

      when_ "the pane's Edit button is pressed", context do
        AppReset.click_element_at!(:edit_todo)
        assert AppReset.wait_for_view(& &1.editing?), "Edit did not open the editor"
        assert AppReset.wait_for_on_screen?([:cancel_edit, :save_todo])
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the editor draws a Description label where the viewer did", context do
        assert context.viewer_count >= 1, "the viewer drew no Description label"
        editor_count = described()

        if editor_count != context.viewer_count do
          flunk(
            "the viewer drew #{context.viewer_count} \"Description\" runs, " <>
              "the editor #{editor_count}: its description box is unlabelled"
          )
        end

        {:ok, context}
      end
    end
  end
end
