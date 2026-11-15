defmodule TodoMe.PickerRowShowsItsMatchSpex do
  @moduledoc """
  A picker row whose TODO was listed for a word deep in a long title shows
  that word: the row reads "…Zanzibar …" instead of the title's first
  words cut at the row's edge.

  From QA B-382 (shift 20261018-030001): in the details pane's "+ blocked
  by…" and "↳ make subtask of…" pickers, a TODO listed because its 40th
  word matched was drawn as its opening words and a "…", so nothing on the
  row said why it was there. Typed with real keys after a press on the
  field; asserted on the drawn text runs.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @waiting "Water the plants"
  @long String.duplicate("Filler word ", 30) <> "Zanzibar spice order"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  # Setup through the store, not the gesture under test.
  defp create!(title) do
    TodoStore.create_todo(%{title: title})
    assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == title end))
  end

  defp open!(title) do
    assert AppReset.wait_for_text?(title)
    Process.sleep(300)
    AppReset.click_todo!(title)
    uuid = AppReset.todo!(title).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "clicking the row did not open #{title}"
  end

  defp focus_field!(field, focus) do
    assert AppReset.wait_for_on_screen?([field])
    Process.sleep(300)
    AppReset.click_element_at!(field)

    assert AppReset.wait_for_view(&(&1.focus == focus)),
           "the press left focus at #{inspect(AppReset.view().focus)}"

    Process.sleep(200)
  end

  defp zanzibar_runs,
    do: Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/Filler|Zanzibar/))

  spex "A picker row shows the word it matched",
    description: "a long title listed for a deep word is drawn from that word",
    tags: [:details, :blocked_by, :subtasks] do
    scenario "\"zanzibar\" typed in + blocked by… shows Zanzibar on the row" do
      given_ "a TODO whose 31st word is Zanzibar, and \"#{@waiting}\" open", context do
        AppReset.reset!()
        create!(@long)
        open!(@waiting)
        {:ok, context}
      end

      when_ "\"zanzibar\" is typed in the field", context do
        focus_field!(:blocker_pick_field, :blocker_pick)
        Keyboard.type("zanzibar")
        assert AppReset.wait_for_text?("Blocked by — click"), "typing zanzibar listed no TODOs"
        {:ok, context}
      end

      then_ "the listed row reads from Zanzibar on", context do
        assert AppReset.wait_for_text_matching?(~r/^…Zanzibar spice/),
               "no row shows Zanzibar: #{inspect(zanzibar_runs())}"

        {:ok, context}
      end
    end

    scenario "\"zanzibar\" typed in make subtask of… shows Zanzibar on the row" do
      given_ "the same TODO, and \"#{@waiting}\" open", context do
        AppReset.reset!()
        create!(@long)
        open!(@waiting)
        {:ok, context}
      end

      when_ "\"zanzibar\" is typed in the field", context do
        focus_field!(:parent_pick_field, :parent_pick)
        Keyboard.type("zanzibar")

        assert AppReset.wait_for_text?("Make subtask of — click"),
               "typing zanzibar listed no TODOs"

        {:ok, context}
      end

      then_ "the listed row reads from Zanzibar on", context do
        assert AppReset.wait_for_text_matching?(~r/^…Zanzibar spice/),
               "no row shows Zanzibar: #{inspect(zanzibar_runs())}"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
