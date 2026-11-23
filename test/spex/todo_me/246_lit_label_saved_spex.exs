defmodule TodoMe.LitLabelSavedSpex do
  @moduledoc """
  A label lit in the band by Down is the one a save keeps (QA B-359).

  Down lights a label under the Tags field and Enter takes it (B-020), but
  Ctrl+Enter in the New TODO dialog and Ctrl+S in the details editor saved
  the half-typed fragment instead: "groc" beside "groceries", the very
  near-duplicate B-020 was filed to prevent. A save with a label lit now
  takes the lit label, as Enter would have.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @holder "Old idea"
  @label "groceries"
  @fragment "groc"
  @editor_title "Fix the leaking tap"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    # The fixture has no labels: one TODO carries the one this spex lights.
    MemexSeeder.write_as_another_client!(@holder, "someday", [@label])
    :ok
  end

  spex "A lit label is what a save keeps",
    description: "Ctrl+Enter and Ctrl+S take the label Down lit, not the typed fragment",
    tags: [:tags, :keyboard] do
    scenario "the dialog's Ctrl+Enter creates with the lit label" do
      when_ "a fragment is typed in Tags, Down lights the label, and Ctrl+Enter", context do
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)
        Keyboard.type("Lit by Down")
        AppReset.focus_field!(:tag_field)
        Process.sleep(200)
        Keyboard.type(@fragment)
        Process.sleep(300)

        # Down lights "+ new tag …" first, the band's first bubble (T-131); the second Down the
        # match.
        Keyboard.chord(:key_down)
        Process.sleep(200)
        Keyboard.chord(:key_down)
        Process.sleep(300)
        Keyboard.chord(:key_enter, [:ctrl])
        {:ok, context}
      end

      then_ "the new TODO carries the label, not the fragment", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Lit by Down"))
               end),
               "Ctrl+Enter created nothing"

        tags = Enum.find(AppReset.todos().all, &(&1.title == "Lit by Down")).tags
        assert @label in tags, "the lit label was not kept: #{inspect(tags)}"
        refute @fragment in tags, "the fragment was saved instead: #{inspect(tags)}"
        {:ok, context}
      end
    end

    scenario "the editor's Ctrl+S saves the lit label" do
      when_ "the editor's Tags field gets a fragment, Down, then Ctrl+S", context do
        AppReset.click_todo!(@editor_title)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        AppReset.focus_field!(:tag_editor)
        Process.sleep(200)
        Keyboard.type(@fragment)
        Process.sleep(300)

        # Down lights "+ new tag …" first, the band's first bubble (T-131); the second Down the
        # match.
        Keyboard.chord(:key_down)
        Process.sleep(200)
        Keyboard.chord(:key_down)
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "storage has the label and not the fragment", context do
        assert AppReset.wait_for_view(fn view -> not view.editing? end),
               "Ctrl+S did not save the edit"

        assert AppReset.wait_for_todos(fn todos ->
                 @label in Enum.find(todos.all, &(&1.title == @editor_title)).tags
               end),
               "tags: #{inspect(Enum.find(AppReset.todos().all, &(&1.title == @editor_title)).tags)}"

        tags = Enum.find(AppReset.todos().all, &(&1.title == @editor_title)).tags
        refute @fragment in tags, "the fragment was saved too: #{inspect(tags)}"
        {:ok, context}
      end
    end
  end
end
