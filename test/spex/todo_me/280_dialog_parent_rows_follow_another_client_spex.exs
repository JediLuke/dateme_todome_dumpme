defmodule TodoMe.DialogParentRowsFollowAnotherClientSpex do
  @moduledoc """
  The New TODO dialog's "Make subtask of…" column is redrawn when another
  memex client changes what it offers, so the row a press lands on is the
  TODO it picks.

  From QA B-391, B-390's leftover. A press (and Enter) took the TODO at the
  row's number from the live store, but a store snapshot redrew the dialog
  only when its similar titles changed: after another client renamed "Fix
  the leaking tap" to "Pla", the column still drew "Water the plants" first
  while a press on that row made the draft a subtask of "Pla", never drawn.
  A search for "cobalt" keeps the renamed TODO out of the list, so the
  column is the only place that can draw it. Typed with real key presses;
  the row picked by mouse.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @title "Parent kept 280"
  @renamed "Fix the leaking tap"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)

    on_exit(fn -> TodoStore.set_search("") end)
    :ok
  end

  defp created(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))

  defp subtask_of(nil), do: nil

  defp subtask_of(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(link.kind) == "subtask_of", do: link.uuid
    end)
  end

  spex "The New TODO dialog's Make subtask of… rows follow another client's write",
    description: "a press picks the TODO drawn on the row pressed",
    tags: [:subtasks, :create, :new_todo, :another_client] do
    scenario "another client renames a TODO to Pla, the column draws it, a press picks it" do
      given_ "Make subtask of… lists the TODOs matching pla, the list searched for cobalt",
             context do
        AppReset.reset!()
        AppReset.reset_view!()
        # Setup through the store, not the gesture under test.
        TodoStore.set_search("cobalt")
        assert AppReset.wait_for_no_text?(@renamed), "the search left #{@renamed} listed"
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
        Process.sleep(400)
        Keyboard.type(@title)
        Process.sleep(200)
        AppReset.click_element_at!(:parent_field)
        Process.sleep(300)
        Keyboard.type("pla")

        assert AppReset.wait_for_text?("Make subtask of — click to choose"),
               "pla listed no TODOs"

        {:ok, context}
      end

      when_ "another client renames a TODO to Pla", context do
        :ok = MemexSeeder.rename_as_another_client!(@renamed, "Pla")
        {:ok, Map.put(context, :pla, AppReset.todo!("Pla"))}
      end

      then_ "the column draws Pla", context do
        assert AppReset.wait_for_text_matching?(~r/^Pla$/),
               "the column kept its old rows, so a press on one picks another TODO: " <>
                 inspect(Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/pla/i)))

        {:ok, context}
      end

      when_ "the first row is pressed and Create", context do
        Process.sleep(300)
        AppReset.click_element_at!(:similar_todo_0)
        assert AppReset.wait_for_text?("↳ Pla"), "the press did not pick a parent"
        Process.sleep(600)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "the new TODO is a subtask of Pla, the TODO drawn there", context do
        pla = context.pla.uuid

        assert AppReset.wait_for_todos(fn _todos -> subtask_of(created(@title)) == pla end),
               "stored #{inspect(created(@title) && created(@title).links)}, " <>
                 "expected a subtask of Pla (#{pla})"

        {:ok, context}
      end
    end
  end
end
