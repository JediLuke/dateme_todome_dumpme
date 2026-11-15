defmodule TodoMe.SearchEscWhileEditingSpex do
  @moduledoc """
  With the details editor holding a draft, a search typed and then left
  with Esc keeps the editor and its draft, and hands the keyboard back to
  it: the next keys type there, and Save stores them.

  From QA B-271 (shift 20261016-073001): the pane heard the bar's Esc as
  its own "Esc cancels the edit", and the draft was thrown away without a
  word. Enter in the bar (no suggestion lit) is the other way out of it:
  it sent the keyboard to `:list`, where the next keys reached neither
  field (QA B-273). Typed with real key presses; the bar and Save are
  pressed by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @source "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  spex "search left with Esc or Enter while editing",
    description: "Esc or Enter in the search bar mid-edit keeps the editor and its draft",
    tags: [:search, :edit, :focus] do
    scenario "a title draft, a search typed, then Esc and more typing" do
      given_ "the source's title is being edited, with a draft", context do
        {:ok, Map.put(context, :uuid, start_draft!())}
      end

      when_ "water is searched, Esc pressed in the bar, and Q typed", context do
        AppReset.click_element_at!(:search_field)
        Process.sleep(500)
        Keyboard.type("water")
        assert AppReset.wait_for_todos(&(&1.search == "water")), "water was not searched"
        Process.sleep(300)
        Keyboard.chord(:key_esc)
        Process.sleep(600)
        Keyboard.type("Q")
        {:ok, context}
      end

      then_ "the editor stayed open, Q joins the draft, and Save stores it", context do
        Process.sleep(300)

        assert AppReset.wait_for_view(&(&1.editing? and &1.pane_unsaved?)),
               "Esc in the search bar closed the editor: " <>
                 inspect(Map.take(AppReset.view(), [:editing?, :pane_unsaved?, :focus]))

        assert AppReset.todos().search == "water", "Esc in the bar dropped the search"
        AppReset.click_element_at!(:save_todo)

        assert AppReset.wait_for_todos(fn _todos ->
                 stored(context.uuid).title == "#{@source} DRAFTQ"
               end),
               "stored title #{inspect(stored(context.uuid).title)}"

        {:ok, context}
      end
    end

    scenario "a title draft, a search typed, then Enter and more typing" do
      given_ "the source's title is being edited, with a draft", context do
        {:ok, Map.put(context, :uuid, start_draft!())}
      end

      when_ "water is searched, Enter pressed in the bar, and R typed", context do
        AppReset.click_element_at!(:search_field)
        Process.sleep(500)
        Keyboard.type("water")
        assert AppReset.wait_for_todos(&(&1.search == "water")), "water was not searched"
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        Process.sleep(600)
        Keyboard.type("R")
        {:ok, context}
      end

      then_ "R joins the draft, the search stays, and Save stores it", context do
        Process.sleep(300)
        assert AppReset.wait_for_view(&(&1.editing? and &1.pane_unsaved?))
        assert AppReset.todos().search == "water", "Enter in the bar dropped the search"
        AppReset.click_element_at!(:save_todo)

        assert AppReset.wait_for_todos(fn _todos ->
                 stored(context.uuid).title == "#{@source} DRAFTR"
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
