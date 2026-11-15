defmodule TodoMe.PaneMakeSubtaskOfSpex do
  @moduledoc """
  The details pane's "↳ make subtask of…" field, beside New subtask…: three
  or more characters list the TODOs the open one could hang off, above the
  field; a press on one (or Enter for the first) moves the open TODO under
  it. Storage holds the `subtask_of` link and a history line naming the old
  parent, the list still shows the TODO (its new parent opened) and the
  status line says what moved where.

  From QA Q-025 piece c (the user's answer: "that make subtask of option
  should also exist in the todo details pane"). Typed with real key
  presses; the TODO is opened and the row picked by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Plan the cobalt expedition"
  @moved "Old idea"
  @second_parent "Water the plants"
  @entered "Write TodoMe spex"
  @pasted "Read Widgex guide"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp open_in_pane!(title) do
    AppReset.reset_view!()
    assert AppReset.wait_for_text?(@parent)
    Process.sleep(300)
    AppReset.click_todo!(title)
    uuid = AppReset.todo!(title).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "pressing #{inspect(title)} did not open it in the pane"

    assert AppReset.wait_for_on_screen?([:subtask_field])
    Process.sleep(300)
  end

  defp type_parent_query!(query) do
    AppReset.click_element_at!(:parent_pick_field)
    Process.sleep(300)
    Keyboard.type(query)

    assert AppReset.wait_for_text?("Make subtask of — click"),
           "typing #{inspect(query)} into make subtask of… listed no TODOs"
  end

  defp parent_uuid(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(Map.get(link, :kind)) == "subtask_of", do: Map.get(link, :uuid)
    end)
  end

  defp stored(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))

  spex "Make subtask of… in the details pane",
    description: "an existing TODO is moved under one picked in its own pane",
    tags: [:subtasks, :details] do
    scenario "a pressed row becomes the open TODO's parent, and the list still shows it" do
      given_ "a top-level TODO is open in the pane", context do
        open_in_pane!(@moved)
        assert parent_uuid(stored(@moved)) == nil
        {:ok, Map.put(context, :parent, AppReset.todo!(@parent))}
      end

      when_ "make subtask of… is given a query and its first row pressed", context do
        type_parent_query!("cobalt exp")
        Process.sleep(200)
        AppReset.click_element_at!(:parent_pick_0)
        {:ok, context}
      end

      then_ "storage holds the link and a history line naming the old parent", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 parent_uuid(stored(@moved)) == context.parent.uuid
               end),
               "#{inspect(@moved)} was not moved under #{inspect(@parent)}: " <>
                 inspect(stored(@moved).links)

        assert Enum.any?(stored(@moved).history || [], &(&1.log =~ "Parent: top level")),
               "no history line names the old parent: #{inspect(stored(@moved).history)}"

        {:ok, context}
      end

      then_ "the list still shows it, the pane stays on it, and the status line says so",
            context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.visible, &(&1.title == @moved))
               end),
               "the moved TODO vanished from the list (its new parent stayed shut)"

        assert AppReset.view().selected_uuid == AppReset.todo!(@moved).uuid
        assert AppReset.wait_for_no_text?("Make subtask of — click")

        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: text} when is_binary(text), view.status_message) and
                   view.status_message.text == ~s(Moved "#{@moved}" under "#{@parent}")
               end),
               "status line: #{inspect(AppReset.view().status_message)}"

        {:ok, context}
      end
    end

    scenario "Enter takes the first row" do
      given_ "another TODO is open, with a query typed", context do
        open_in_pane!(@entered)
        type_parent_query!("water the")
        {:ok, Map.put(context, :parent, AppReset.todo!(@second_parent))}
      end

      when_ "Enter is pressed in the field", context do
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the TODO is moved under the first row's TODO", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 parent_uuid(stored(@entered)) == context.parent.uuid
               end),
               "Enter moved nothing: #{inspect(stored(@entered).links)}"

        assert AppReset.wait_for_no_text?("Make subtask of — click")
        {:ok, context}
      end
    end

    # As the New TODO dialog's field does (QA B-189).
    scenario "Esc empties the field and moves nothing" do
      given_ "a query lists candidates", context do
        open_in_pane!(@second_parent)
        type_parent_query!("cobalt exp")
        {:ok, context}
      end

      when_ "Esc is pressed", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the candidates go, the list has the keyboard, and nothing moved", context do
        assert AppReset.wait_for_no_text?("Make subtask of — click"),
               "Esc left the candidates up"

        # The field's own line, not "Plan the cobalt expedition" (a substring).
        Process.sleep(400)

        refute AppReset.wait_for_text_matching?(~r/^cobalt exp$/, 300),
               "Esc left the query in the field"

        assert AppReset.wait_for_view(&(&1.focus == :list))
        assert parent_uuid(stored(@second_parent)) == nil
        {:ok, context}
      end
    end

    # QA B-197: a pasted line break stayed in the one-line field, whose two
    # lines were then drawn over each other.
    scenario "two pasted lines become one query" do
      given_ "a TODO is open and the clipboard holds two lines", context do
        clipboard = ScenicWidgets.Clipboard.adapter()
        previous = clipboard.paste()
        :ok = clipboard.copy("water\nthe plants")

        assert Enum.any?(1..40, fn _ ->
                 clipboard.paste() == {:ok, "water\nthe plants"} or (Process.sleep(50) && false)
               end),
               "the clipboard never held the two lines"

        open_in_pane!(@pasted)
        AppReset.click_element_at!(:parent_pick_field)
        Process.sleep(300)
        {:ok, Map.merge(context, %{previous: previous, clipboard: clipboard})}
      end

      when_ "they are pasted into make subtask of… with Ctrl+V", context do
        Keyboard.chord(:key_v, [:ctrl])
        {:ok, context}
      end

      then_ "the field shows one line, and Enter moves the TODO under its match", context do
        assert AppReset.wait_for_text_matching?(~r/^water the plants$/),
               "the field does not show the pasted lines as one: \"water the plants\""

        Keyboard.chord(:key_enter)
        parent = AppReset.todo!(@second_parent).uuid

        assert AppReset.wait_for_todos(fn _todos ->
                 parent_uuid(stored(@pasted)) == parent
               end),
               "Enter after the paste moved nothing: #{inspect(stored(@pasted).links)}"

        case context.previous do
          {:ok, text} -> context.clipboard.copy(text)
          _nothing -> :ok
        end

        {:ok, context}
      end
    end
  end
end
