defmodule TodoMe.DoubleClickTagSuggestionSpex do
  @moduledoc """
  A double-click on a label in the band under the Tags field adds that one
  label, as a click does, in the New TODO dialog and in the details editor.

  From QA B-335 (shift 20261017-083001, P2-03 pass 2): the first press added
  the label and emptied the field, so the band redrew every other label
  from its first row and the next one lay under the pointer: the second
  press added that label too. Same family as B-324 (a chip's ×) and B-334
  (a search suggestion).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @holder "Old idea"
  @edited "Write TodoMe spex"
  @new_title "Band double-click spex"
  # Labels of one length that nothing else in the fixture carries, so the
  # band after the pick holds the other one alone, drawn where the first was.
  @labels ["dclka", "dclkb"]
  @markers ["#TODO", "TODO", "#todo", "todo"]

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  # The user's labels, in storage order: not the TODO marker, not an ISO day.
  defp labels(todos, title) do
    case Enum.find(todos.all, &(&1.title == title)) do
      %{tags: tags} ->
        Enum.reject(tags, &(&1 in @markers or Regex.match?(~r/^\d{4}-\d{2}-\d{2}$/, &1)))

      nil ->
        nil
    end
  end

  defp seed_labels! do
    holder = AppReset.todo!(@holder)
    MemexSeeder.write_as_another_client!(@holder, holder.data, @labels)
  end

  defp screen_centre!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => inspect(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  # Types the shared stem, then double-clicks the band's first label, at a
  # person's pace (the pointer's second press 200 ms after the first).
  # Returns the label that was under the pointer.
  defp double_click_first_label! do
    Process.sleep(200)
    Keyboard.type("dclk")
    Process.sleep(600)

    {label, {x, y}} =
      @labels
      |> Enum.map(&{&1, screen_centre!({:tag_suggestion, &1})})
      |> Enum.min_by(fn {_label, {x, y}} -> {y, x} end)

    Probes.click(x, y)
    Process.sleep(200)
    Probes.click(x, y)
    Process.sleep(900)
    label
  end

  spex "A double-click on a label in the band adds one label",
    description: "the second press does not add the label redrawn under it",
    tags: [:tags, :edit, :create, :double_click] do
    scenario "the New TODO dialog: the band's first label double-clicked, then Create" do
      given_ "two labels in use, and the New TODO dialog with the Tags field focused",
             context do
        AppReset.reset!()
        seed_labels!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "n opened no dialog"
        assert AppReset.wait_for_on_screen?([:create_todo]), "the dialog is not on screen"
        AppReset.focus_field!(:tag_field)
        {:ok, context}
      end

      when_ "the band's first label is double-clicked, a title typed and Create pressed",
            context do
        picked = double_click_first_label!()
        assert AppReset.view().dialog == :new_todo, "the double-click closed the dialog"
        AppReset.focus_field!(:title_field)
        Keyboard.type(@new_title)
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, Map.put(context, :picked, picked)}
      end

      then_ "the new TODO carries the double-clicked label alone", context do
        assert AppReset.wait_for_todos(&(labels(&1, @new_title) == [context.picked])),
               "labels now: #{inspect(labels(AppReset.todos(), @new_title))}, " <>
                 "want #{inspect([context.picked])}"

        {:ok, context}
      end
    end

    scenario "the details editor: the band's first label double-clicked, then Save" do
      given_ "two labels in use, and \"#{@edited}\" in the editor with Tags focused",
             context do
        AppReset.reset!()
        seed_labels!()
        before = labels(AppReset.todos(), @edited)
        AppReset.click_todo!(@edited)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e opened no editor"
        Process.sleep(500)
        AppReset.focus_field!(:tag_editor)
        {:ok, Map.put(context, :before, before)}
      end

      when_ "the band's first label is double-clicked and the editor saved", context do
        picked = double_click_first_label!()
        Probes.click_element("save_todo")
        {:ok, Map.put(context, :picked, picked)}
      end

      then_ "only the double-clicked label was added", context do
        want = context.before ++ [context.picked]

        assert AppReset.wait_for_todos(&(labels(&1, @edited) == want)),
               "labels now: #{inspect(labels(AppReset.todos(), @edited))}, want #{inspect(want)}"

        {:ok, context}
      end
    end
  end
end
