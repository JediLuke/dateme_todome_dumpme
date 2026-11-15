defmodule TodoMe.RefusedRowPressAfterBarSpex do
  @moduledoc """
  With the details editor holding a draft, a trip through the search bar
  and back into the editor's description by mouse leaves the description
  typing; a press on another row is then refused ("Unable to switch TODO")
  and changes nothing, keyboard included: the next keys still type into
  the description.

  From QA B-276 (shift 20261016-103001): a press on an editor field takes
  the keys without telling the view, so after the bar had released them
  the view still said `:list`; the pane's hand-back after a refused press
  (B-168) needs `:details`, so the next keys went nowhere. Typed with real
  key presses; the bar, the description and the row are pressed by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @source "Old idea"
  @other "Water the plants"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  spex "a refused row press after the bar and back into the description",
    description: "the keyboard stays with the description after a refused switch",
    tags: [:search, :edit, :focus] do
    scenario "a title draft, a search, the description pressed and typed, another row pressed" do
      given_ "the source's title is being edited, with a draft", context do
        {:ok, Map.put(context, :uuid, start_draft!())}
      end

      when_ "the bar is typed in, the description pressed and typed, then a row pressed",
            context do
        AppReset.click_element_at!(:search_field)
        Process.sleep(500)
        Keyboard.type("the")
        assert AppReset.wait_for_todos(&(&1.search == "the")), "the was not searched"
        Process.sleep(300)
        AppReset.click_element_at!(:description_editor)
        Process.sleep(500)
        Keyboard.type("D")
        Process.sleep(300)
        AppReset.click_todo!(@other)

        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: "Unable to switch" <> _}, view.status_message)
               end),
               "the press on #{inspect(@other)} was not refused"

        Process.sleep(400)
        Keyboard.type("Q")
        Process.sleep(400)
        {:ok, context}
      end

      then_ "Q follows D in the description, the search is untouched, Save stores both",
            context do
        assert AppReset.todos().search == "the",
               "a key reached the search bar: " <> inspect(AppReset.todos().search)

        assert AppReset.view().selected_uuid == context.uuid, "the open TODO changed"
        assert AppReset.wait_for_view(&(&1.editing? and &1.pane_unsaved?))
        AppReset.click_element_at!(:save_todo)

        assert AppReset.wait_for_todos(fn _todos ->
                 stored(context.uuid).title == "#{@source} DRAFT"
               end),
               "stored title #{inspect(stored(context.uuid).title)}"

        assert String.contains?(stored(context.uuid).data || "", "DQ"),
               "Q did not reach the description: stored " <>
                 inspect(stored(context.uuid).data)

        {:ok, context}
      end
    end
  end

  # Old idea opened, its editor opened with `e`, and " DRAFT" typed into
  # the title; returns its uuid.
  defp start_draft! do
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
    Keyboard.type(" DRAFT")
    assert AppReset.wait_for_view(& &1.pane_unsaved?), "the draft was not typed"
    uuid
  end
end
