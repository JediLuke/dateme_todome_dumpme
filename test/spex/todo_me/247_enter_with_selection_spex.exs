defmodule TodoMe.EnterWithSelectionSpex do
  @moduledoc """
  Enter with text selected leaves the field alive (QA B-360).

  A field that adds what was typed on Enter empties itself afterwards. The
  contrib field's text put kept the old selection, and drawing it past the
  end of the empty text crashed the field: the dialog's Tags, the editor's
  Tags and "+ add a subtask…" took no more typing until a restart.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @parent "Fix the leaking tap"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "Enter with text selected",
    description: "the field adds the text, empties, and takes the next label",
    tags: [:tags, :subtasks, :keyboard] do
    scenario "the dialog's Tags field takes a second label after a selected one" do
      when_ "a label is typed, its end selected, Enter, a second label, Ctrl+Enter", context do
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)
        Keyboard.type("Selected label")
        AppReset.focus_field!(:tag_field)
        Process.sleep(200)
        Keyboard.type("firstlabel")
        Keyboard.chord(:key_left, [:shift])
        Keyboard.chord(:key_left, [:shift])
        Process.sleep(200)
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        Keyboard.type("second")
        Process.sleep(200)
        Keyboard.chord(:key_enter, [:ctrl])
        {:ok, context}
      end

      then_ "the TODO carries both labels", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Selected label"))
               end),
               "Ctrl+Enter created nothing"

        tags = Enum.find(AppReset.todos().all, &(&1.title == "Selected label")).tags
        assert "firstlabel" in tags, "the first label was lost: #{inspect(tags)}"
        assert "second" in tags, "the field took no more typing: #{inspect(tags)}"
        {:ok, context}
      end
    end

    scenario "the subtask field takes a second subtask after a selected one" do
      when_ "a subtask is typed, its end selected, Enter, then another", context do
        AppReset.click_todo!(@parent)
        Process.sleep(600)
        AppReset.focus_field!(:subtask_field)
        Process.sleep(200)
        Keyboard.type("Sub one")
        Keyboard.chord(:key_left, [:shift])
        Keyboard.chord(:key_left, [:shift])
        Process.sleep(200)
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        Keyboard.type("Sub two")
        Process.sleep(200)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "both subtasks exist", context do
        assert AppReset.wait_for_todos(fn todos ->
                 titles = Enum.map(todos.all, & &1.title)
                 "Sub one" in titles and "Sub two" in titles
               end),
               "titles: #{inspect(Enum.map(AppReset.todos().all, & &1.title))}"

        {:ok, context}
      end
    end
  end
end
