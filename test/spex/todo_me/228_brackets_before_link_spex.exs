defmodule TodoMe.BracketsBeforeLinkSpex do
  @moduledoc """
  Brackets typed before a link stay in the description as the viewer draws
  it.

  From QA B-339 (shift 20261017-085001, P2-06 pass 2): `[[[[wat` picked on
  its innermost `[[` stores `[[[Water the plants](memex://…)`. memelex's
  link pattern matches from the first `[`, so the two stray brackets were
  the link's display text, and the viewer, which draws a link as its
  target's title, dropped them.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @source "Old idea"
  @original "no priority, needs triage"
  @target "Water the plants"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  spex "Brackets typed before a link are still drawn",
    description: "the viewer shows the [[ the user typed, then the link",
    tags: [:details, :links, :hostile_input] do
    scenario "[[[[wat picked on its innermost [[, saved, read in the viewer" do
      given_ "the source's description is being edited, the caret at its start", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?(@source)
        Process.sleep(300)
        AppReset.click_todo!(@source)
        uuid = AppReset.todo!(@source).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@source)} did not open it"

        Process.sleep(400)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
        assert AppReset.wait_for_on_screen?([:cancel_edit, :save_todo])
        Process.sleep(400)
        AppReset.click_element_at!(:description_editor)
        Process.sleep(300)
        Keyboard.chord(:key_home)
        Process.sleep(200)
        {:ok, Map.merge(context, %{uuid: uuid, target: AppReset.todo!(@target)})}
      end

      when_ "[[[[wat is typed, its row picked with Enter, and the edit saved", context do
        Keyboard.type("[[[[wat")
        assert AppReset.wait_for_text?("Link to — click"), "[[[[wat listed no TODOs"
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(500)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "storage holds [[ then the link, and the viewer draws the [[", context do
        expected = "[[[#{@target}](memex://#{context.target.uuid})#{@original}"

        assert AppReset.wait_for_todos(fn _todos -> stored(context.uuid).data == expected end),
               "stored #{inspect(stored(context.uuid).data)}, expected #{inspect(expected)}"

        assert AppReset.wait_for_view(&(not &1.editing?)), "Ctrl+S left the editor open"

        assert AppReset.wait_for_text_matching?(~r/^\[\[$/),
               "the viewer dropped the [[ typed before the link"

        assert AppReset.wait_for_text?(@target)
        {:ok, context}
      end
    end
  end
end
