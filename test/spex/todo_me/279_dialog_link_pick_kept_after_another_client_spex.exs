defmodule TodoMe.DialogLinkPickKeptAfterAnotherClientSpex do
  @moduledoc """
  The New TODO dialog's `[[` picker keeps the TODO Down lit when another
  memex client changes what it offers: Enter links the row that was drawn
  lit, not whichever TODO now sits at its row number.

  From QA B-390, the dialog's half (spex 278 is the details editor's). A
  store snapshot redrew the dialog only when its similar titles changed,
  and Enter looked its row up in the new rows. `[[pla` offers "Water the
  plants", then "Plan the cobalt expedition"; another client renames "Fix
  the leaking tap" to "Pla", an exact match that sorts above Plan. Typed
  with real key presses.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @title "Link kept 279"
  @cobalt "Plan the cobalt expedition"
  @renamed "Fix the leaking tap"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  defp created(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))

  spex "The New TODO dialog's [[ picker keeps its lit row through another client's write",
    description: "Enter links the TODO Down lit, after another client adds a match above it",
    tags: [:links, :create, :new_todo, :keyboard, :another_client] do
    scenario "Down lights Plan, another client renames a TODO to Pla, Enter links Plan" do
      given_ "a new TODO's description has the keyboard", context do
        AppReset.reset!()
        AppReset.reset_view!()
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
        Process.sleep(400)
        Keyboard.type(@title)
        Process.sleep(200)
        AppReset.click_element_at!(:description_field)
        Process.sleep(300)
        {:ok, Map.put(context, :cobalt, AppReset.todo!(@cobalt))}
      end

      when_ "see [[pla is typed and Down lights the second row", context do
        Keyboard.type("see [[pla")
        assert AppReset.wait_for_text?("Link to — click"), "[[pla listed no TODOs"
        Process.sleep(300)
        Keyboard.chord(:key_down)
        Process.sleep(300)
        {:ok, context}
      end

      and_ "another client renames a TODO to Pla, then Enter, typing and Ctrl+Enter", context do
        :ok = MemexSeeder.rename_as_another_client!(@renamed, "Pla")
        Process.sleep(500)
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        Keyboard.type(" X")
        Process.sleep(300)
        Keyboard.chord(:key_enter, [:ctrl])
        {:ok, context}
      end

      then_ "Plan, the row Down lit, is the TODO linked", context do
        expected = "see [#{@cobalt}](memex://#{context.cobalt.uuid}) X"

        assert AppReset.wait_for_todos(fn _todos ->
                 match?(%{data: ^expected}, created(@title))
               end),
               "stored #{inspect(created(@title) && created(@title).data)}, " <>
                 "expected #{inspect(expected)}"

        {:ok, context}
      end
    end
  end
end
