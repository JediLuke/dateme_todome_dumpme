defmodule TodoMe.LinkPickKeptAfterAnotherClientSpex do
  @moduledoc """
  The details editor's `[[` picker keeps the TODO Down lit when another
  memex client changes what it offers: Enter links the row that was drawn
  lit, not whichever TODO now sits at its row number.

  From QA B-390 (B-388's shape: a highlight held as a row number over rows
  a snapshot can change). While the description is typed into, a store
  snapshot left the picker undrawn, and Enter and a press looked their row
  up in the new rows. `[[pla` offers "Water the plants", then "Plan the
  cobalt expedition"; another client renames "Fix the leaking tap" to
  "Pla", an exact match that sorts above Plan. Typed with real key presses.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @source "Old idea"
  @original "no priority, needs triage"
  @cobalt "Plan the cobalt expedition"
  @renamed "Fix the leaking tap"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  defp link(title), do: "[#{title}](memex://#{AppReset.todo!(title).uuid})"

  spex "The [[ picker's lit row survives another client's write",
    description: "Enter links the TODO Down lit, after another client adds a match above it",
    tags: [:links, :edit, :keyboard, :another_client] do
    scenario "Down lights Plan, another client renames a TODO to Pla, Enter links Plan" do
      given_ "the source's description is being edited, the caret at its end", context do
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
        Keyboard.chord(:key_end)
        Process.sleep(200)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "[[pla is typed and Down lights the second row", context do
        Keyboard.type(" [[pla")
        assert AppReset.wait_for_text?("Link to — click"), "[[pla listed no TODOs"
        Process.sleep(300)
        Keyboard.chord(:key_down)
        Process.sleep(300)
        {:ok, context}
      end

      and_ "another client renames a TODO to Pla, then Enter, typing and Ctrl+S", context do
        :ok = MemexSeeder.rename_as_another_client!(@renamed, "Pla")
        Process.sleep(500)
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        Keyboard.type(" X")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "Plan, the row Down lit, is the TODO linked", context do
        expected = "#{@original} #{link(@cobalt)} X"

        assert AppReset.wait_for_todos(fn _todos -> stored(context.uuid).data == expected end),
               "stored #{inspect(stored(context.uuid).data)}, expected #{inspect(expected)}"

        {:ok, context}
      end
    end
  end
end
