defmodule TodoMe.UndoAfterTagTakenSpex do
  @moduledoc """
  Ctrl+Z in a field the host has just emptied after a pick never walks back
  into what was picked.

  From QA F-022 (T-89, shift 20261121-110401): once "home" was a chip,
  Ctrl+Z in the empty Tags field brought back "hom", then "ho", and Enter
  (or the pane's Save, which takes a half-typed tag) stored "ho" as a second
  tag. The same in "Make subtask of…" after a pick: the field came back as
  "W" and Create was refused while the heading still named the parent. The
  host empties the field after a pick; it now takes the field's history
  with it, so Ctrl+Z stops at empty.

  Each case is its own `spex`, so a red run shows every route red.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @markers ["#TODO", "TODO", "#todo", "todo"]

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp stored(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))
  defp titles, do: inspect(Enum.map(AppReset.todos().all, & &1.title))

  defp labels(todo),
    do: Enum.reject(todo.tags, &(&1 in @markers or Regex.match?(~r/^\d{4}-\d{2}-\d{2}$/, &1)))

  defp subtask_of(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(link.kind) == "subtask_of", do: link.uuid
    end)
  end

  defp open_new_todo! do
    AppReset.click_element_at!(:new_todo)
    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
    Process.sleep(400)
  end

  defp undo(times) do
    for _ <- 1..times do
      Keyboard.chord(:key_z, [:ctrl])
      Process.sleep(200)
    end
  end

  spex "New TODO's Tags: Ctrl+Z after a tag is taken stops at empty",
    description: "no fragment of a taken tag comes back and gets stored",
    tags: [:new_todo, :tags, :keyboard] do
    scenario "home is taken, wo typed, Ctrl+Z four times, Enter, Create" do
      when_ "the tag is taken and Ctrl+Z pressed past empty", context do
        AppReset.reset!()
        open_new_todo!()
        Keyboard.type("Tag ghost probe")
        Process.sleep(200)
        AppReset.focus_field!(:tag_field)
        Keyboard.type("home")
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.type("wo")
        Process.sleep(200)
        undo(4)
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "the stored TODO has home and nothing else", context do
        assert AppReset.wait_for_todos(fn _ -> stored("Tag ghost probe") end),
               "nothing stored: " <> titles()

        assert labels(stored("Tag ghost probe")) == ["home"],
               "stored tags: #{inspect(stored("Tag ghost probe").tags)}"

        {:ok, context}
      end
    end
  end

  spex "The details editor's Tags: Ctrl+Z after a tag is taken stops at empty",
    description: "Save takes a half-typed tag, so a fragment would be written at once",
    tags: [:edit, :tags, :keyboard] do
    scenario "home is taken, wo typed, Ctrl+Z four times, Save" do
      when_ "the editor's tag is taken, Ctrl+Z pressed past empty, and saved", context do
        AppReset.reset!()
        todo = AppReset.todo!("Fix the leaking tap")
        AppReset.click_todo!(todo.title)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end), "the editor did not open"
        Process.sleep(500)
        AppReset.focus_field!(:tag_editor)
        Keyboard.type("home")
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        Keyboard.type("wo")
        Process.sleep(200)
        undo(4)
        Probes.click_element("save_todo")
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "storage has home and no fragment of it", context do
        found = fn -> Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)) end

        assert AppReset.wait_for_todos(fn _ -> "home" in labels(found.()) end),
               "home was not saved: #{inspect(found.().tags)}"

        Process.sleep(300)
        assert labels(found.()) == ["home"], "stored tags: #{inspect(found.().tags)}"
        {:ok, context}
      end
    end
  end

  spex "New TODO's Make subtask of…: Ctrl+Z after a pick stops at empty",
    description: "the picked parent stands and Create stores the subtask under it",
    tags: [:new_todo, :subtasks, :keyboard] do
    scenario "Water the plants is picked, Ctrl+Z twice, Create" do
      when_ "a parent is picked by Enter and Ctrl+Z pressed twice in its field", context do
        AppReset.reset!()
        open_new_todo!()
        Keyboard.type("Sub ghost")
        Process.sleep(200)
        AppReset.focus_field!(:parent_field)
        Keyboard.type("Water")
        Process.sleep(400)
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        AppReset.focus_field!(:parent_field)
        undo(2)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "Sub ghost is stored under Water the plants", context do
        assert AppReset.wait_for_todos(fn _ -> stored("Sub ghost") end),
               "Create was refused: nothing stored (#{titles()})"

        assert subtask_of(stored("Sub ghost")) == AppReset.todo!("Water the plants").uuid,
               "stored under #{inspect(subtask_of(stored("Sub ghost")))}"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
