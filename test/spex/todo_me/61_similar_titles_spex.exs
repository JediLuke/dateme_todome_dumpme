defmodule TodoMe.SimilarTitlesSpex do
  @moduledoc """
  QA B-067, INBOX U-005, the user's words: "when we start typing the title,
  could we have similar looking titles show up, this way we can potentially
  try to reduce duplicate TODOs - if I click it, it just opens the old one".

  The titles are typed with real key presses; each similar title is a row
  beside the dialog (`similar_todo_0` is the closest), clicked by name.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  defp open_dialog_and_type!(title) do
    Keyboard.type("n")

    assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end),
           "n did not open the New TODO dialog"

    Process.sleep(500)
    Keyboard.type(title)
    Process.sleep(400)
  end

  defp uuid_of(title) do
    case Enum.find(AppReset.todos().all, &(&1.title == title)) do
      nil -> flunk("no TODO titled #{inspect(title)} in the fixture")
      todo -> todo.uuid
    end
  end

  defp assert_opened!(title) do
    uuid = uuid_of(title)

    assert AppReset.wait_for_view(fn view ->
             view.dialog == nil and view.selected_uuid == uuid
           end),
           "clicking the similar title did not close the dialog and open #{inspect(title)}: " <>
             inspect(Map.take(AppReset.view(), [:dialog, :selected_uuid]))
  end

  # Scenic's semantic registry never forgets a primitive dropped from a live
  # graph, so a row that is no longer drawn may still be "found" (and the
  # click then lands on the dim outside the dialog). Either way, nothing may
  # open.
  defp click_first_row_if_any! do
    try do
      Probes.click_element("similar_todo_0")
    rescue
      RuntimeError -> :not_drawn
    end

    Process.sleep(500)
  end

  spex "Similar titles while typing a new one",
    description: "an existing TODO with a similar title is offered, and a click opens it",
    tags: [:dialog, :similar, :create] do
    scenario "a near-duplicate title offers the old TODO, and a click opens it" do
      given_ "the fixture's TODOs", context do
        AppReset.reset_view!()
        {:ok, Map.put(context, :count, length(AppReset.todos().all))}
      end

      when_ "a near-duplicate title is typed and its similar title clicked", context do
        open_dialog_and_type!("pay the elec")
        Probes.click_element("similar_todo_0")
        {:ok, context}
      end

      then_ "the old TODO is open and nothing was created", context do
        assert_opened!("Pay the electricity bill")
        assert AppReset.todos().cursor == uuid_of("Pay the electricity bill")
        assert length(AppReset.todos().all) == context.count
        refute Enum.any?(AppReset.todos().all, &(&1.title == "pay the elec"))
        {:ok, context}
      end

      and_ "the draft was parked, not thrown away: reopening and Enter creates it", context do
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "pay the elec"))
               end),
               "the parked draft \"pay the elec\" was lost"

        MemexSeeder.reset!()
        {:ok, context}
      end
    end

    scenario "a done TODO is offered too" do
      when_ "the title of a finished TODO is typed and its row clicked", context do
        AppReset.reset_view!()
        open_dialog_and_type!("shipped")
        Probes.click_element("similar_todo_0")
        {:ok, context}
      end

      then_ "the done TODO is open", context do
        assert_opened!("Shipped it")
        {:ok, context}
      end
    end

    scenario "Esc hides only the similar titles" do
      when_ "a near-duplicate is typed and Esc pressed once", context do
        AppReset.reset_view!()
        open_dialog_and_type!("water the pl")
        Keyboard.chord(:key_esc)
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the dialog is still open, draft and all", context do
        assert AppReset.view().dialog == :new_todo, "one Esc closed the whole dialog"
        {:ok, context}
      end

      and_ "the hidden row can't be clicked: nothing opens", context do
        click_first_row_if_any!()
        assert AppReset.view().selected_uuid == nil, "a hidden similar title still opened a TODO"
        AppReset.reset_view!()
        {:ok, context}
      end
    end

    scenario "a second Esc closes the dialog" do
      when_ "a near-duplicate is typed and Esc pressed twice", context do
        AppReset.reset_view!()
        open_dialog_and_type!("water the pl")
        Keyboard.chord(:key_esc)
        Process.sleep(300)
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the dialog is closed and nothing was created", context do
        assert AppReset.wait_for_view(fn view -> view.dialog == nil end),
               "the second Esc did not close the dialog"

        refute Enum.any?(AppReset.todos().all, &(&1.title == "water the pl"))
        AppReset.reset_view!()
        {:ok, context}
      end
    end

    scenario "a TODO the search hides: the search gives way, the filter stays" do
      given_ "an Active filter and a search that hides \"Water the plants\"", context do
        AppReset.reset_view!()
        TodoStore.set_filter(:active)
        TodoStore.set_search("cobalt")
        TodoStore.sync()
        refute Enum.any?(AppReset.todos().visible, &(&1.title == "Water the plants"))
        {:ok, context}
      end

      when_ "its near-duplicate is typed and the similar title clicked", context do
        open_dialog_and_type!("water the pl")
        Probes.click_element("similar_todo_0")
        {:ok, context}
      end

      then_ "it is open, in the list, under the cursor, and the status line says why", context do
        assert_opened!("Water the plants")
        uuid = uuid_of("Water the plants")

        assert AppReset.wait_for_todos(fn todos ->
                 todos.cursor == uuid and Enum.any?(todos.visible, &(&1.uuid == uuid))
               end),
               "the list still hides the opened TODO"

        todos = AppReset.todos()
        assert todos.search == ""
        assert todos.filter == :active, "the filter changed though the search alone hid it"

        assert AppReset.view().status_message.text ==
                 ~s(Opened "Water the plants": the list was hiding it)

        AppReset.reset_view!()
        {:ok, context}
      end
    end

    scenario "a TODO the filter hides: the filter goes to All" do
      given_ "a Done filter, which hides \"Pay the electricity bill\"", context do
        AppReset.reset_view!()
        TodoStore.set_filter(:done)
        TodoStore.sync()
        refute Enum.any?(AppReset.todos().visible, &(&1.title == "Pay the electricity bill"))
        {:ok, context}
      end

      when_ "its near-duplicate is typed and the similar title clicked", context do
        open_dialog_and_type!("pay the elec")
        Probes.click_element("similar_todo_0")
        {:ok, context}
      end

      then_ "it is open and in the list under the cursor, the filter All", context do
        assert_opened!("Pay the electricity bill")
        uuid = uuid_of("Pay the electricity bill")

        assert AppReset.wait_for_todos(fn todos ->
                 todos.cursor == uuid and Enum.any?(todos.visible, &(&1.uuid == uuid))
               end),
               "the list still hides the opened TODO"

        assert AppReset.todos().filter == :all
        AppReset.reset_view!()
        {:ok, context}
      end
    end

    scenario "a new last word still puts the near-duplicate first (B-126)" do
      given_ "a dozen titles that differ only in their last word", context do
        MemexSeeder.reset_with_bulk!(12)
        AppReset.reset_view!()
        {:ok, context}
      end

      when_ "\"Bulk row 009b\" is typed and the first similar title clicked", context do
        open_dialog_and_type!("Bulk row 009b")
        Probes.click_element("similar_todo_0")
        {:ok, context}
      end

      then_ "\"Bulk row 009\" is the one opened, not the first in the alphabet", context do
        assert_opened!("Bulk row 009")
        AppReset.reset_view!()
        MemexSeeder.reset!()
        {:ok, context}
      end
    end

    scenario "an unrelated title offers nothing" do
      when_ "a title like no other is typed", context do
        AppReset.reset_view!()
        open_dialog_and_type!("zebra crossing")
        {:ok, context}
      end

      then_ "there is no similar title to click", context do
        click_first_row_if_any!()
        assert AppReset.view().selected_uuid == nil, "an unrelated title offered a TODO"
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
