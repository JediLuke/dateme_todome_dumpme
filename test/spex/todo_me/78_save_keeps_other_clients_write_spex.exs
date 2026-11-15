defmodule TodoMe.SaveKeepsOtherClientsWriteSpex do
  @moduledoc """
  QA B-127 (shift 20261014-091001): the details editor's Save sent the title,
  description and labels it had opened with, so another client's write to
  the open TODO (an agent rewriting the description, adding a label) was
  silently undone by a Save that only changed the title.

  The other client writes through Memelex while the editor is open; the
  edit is typed with real keys and saved with the Save button.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  spex "Save keeps what another client wrote meanwhile",
    description: "only the fields the user changed are saved; labels merge",
    tags: [:edit, :details, :memex] do
    scenario "another client rewrites the description and adds a label mid-edit" do
      given_ "\"Old idea\" open in the editor, its title being typed into", context do
        AppReset.reset_view!()
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        uuid = AppReset.view().selected_uuid
        Process.sleep(500)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end), "e did not open the editor"
        Process.sleep(600)
        Keyboard.chord(:key_end)
        Keyboard.type(" kept")
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "another client writes, then the user adds a label and presses Save", context do
        MemexSeeder.write_as_another_client!("Old idea", "rewritten by an agent", ["agent"])
        Probes.click_element("tag_editor")
        Process.sleep(300)
        Keyboard.type("mine")
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Probes.click_element("save_todo")
        {:ok, context}
      end

      then_ "the title is saved and the other client's write is still there", context do
        assert AppReset.wait_for_todos(fn _ -> stored(context.uuid).title == "Old idea kept" end),
               "the title edit was not saved: #{inspect(stored(context.uuid).title)}"

        todo = stored(context.uuid)

        assert todo.data == "rewritten by an agent",
               "Save reverted the description: #{inspect(todo.data)}"

        assert "agent" in todo.tags,
               "Save removed the other client's label: #{inspect(todo.tags)}"

        assert "mine" in todo.tags, "the user's own label was not saved: #{inspect(todo.tags)}"
        AppReset.reset_view!()
        MemexSeeder.reset!()
        {:ok, context}
      end
    end
  end
end
