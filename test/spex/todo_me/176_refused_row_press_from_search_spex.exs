defmodule TodoMe.RefusedRowPressFromSearchSpex do
  @moduledoc """
  With the details editor holding a draft and the search bar being typed
  in, a press on another row is refused ("Unable to switch TODO") and
  changes nothing, keyboard included: the next keys still type into the
  search bar, and the draft is kept.

  From QA B-274 (shift 20261016-075001): the press blurred the bar, the
  keyboard fell to `:list`, which takes no typing while the editor is
  open, and the pane gives back only a field of its own, so the next keys
  reached neither the bar nor the editor. Typed with real key presses;
  the bar and the row are pressed by mouse.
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

  spex "a refused row press while the search bar is typed in mid-edit",
    description: "the keyboard stays with the search bar after a refused switch",
    tags: [:search, :edit, :focus] do
    scenario "a title draft, a search typed, another row pressed, then more typing" do
      given_ "the source's title is being edited, with a draft", context do
        {:ok, Map.put(context, :uuid, start_draft!())}
      end

      when_ "the is searched, another row pressed, and Q typed", context do
        AppReset.click_element_at!(:search_field)
        Process.sleep(500)
        Keyboard.type("the")
        assert AppReset.wait_for_todos(&(&1.search == "the")), "the was not searched"
        Process.sleep(300)
        AppReset.click_todo!(@other)

        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: "Unable to switch" <> _}, view.status_message)
               end),
               "the press on #{inspect(@other)} was not refused"

        Process.sleep(400)
        Keyboard.type("Q")
        {:ok, context}
      end

      then_ "Q is in the search, the draft is untouched, and Save stores it", context do
        assert AppReset.wait_for_todos(&(&1.search == "theQ")),
               "Q did not reach the search bar: search " <>
                 inspect(AppReset.todos().search) <>
                 ", view " <> inspect(Map.take(AppReset.view(), [:focus, :editing?]))

        assert AppReset.view().selected_uuid == context.uuid, "the open TODO changed"
        assert AppReset.wait_for_view(&(&1.editing? and &1.pane_unsaved?))
        AppReset.click_element_at!(:save_todo)

        assert AppReset.wait_for_todos(fn _todos ->
                 stored(context.uuid).title == "#{@source} DRAFT"
               end),
               "stored title #{inspect(stored(context.uuid).title)}"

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
