defmodule TodoMe.ParentPickFieldScrollSpex do
  @moduledoc """
  The details pane's "↳ make subtask of…" field shows its start again after
  a query wider than the field is emptied, by Esc or by a pick.

  From QA B-252 (B-251's note): both emptied the field with a plain text
  put, which moves the caret but keeps the horizontal scroll the long query
  left, so the empty field's hint (and, focused again, its caret) sat off its
  left edge. As spex 143 and 151, the field's scroll is read from its
  process: Scenic's text table reports the hint "there" either way.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Plan the cobalt expedition"
  @moved "Old idea"
  # 45 characters of 12 px mono, about 324 px: wider than the 260-px field,
  # and every word matches the parent's title, so it still lists it.
  @long_query "plan cobalt expedition plan cobalt expedition"
  # 26 characters of 16 px mono, about 250 px: wider than the 170-px Tags.
  @long_label "averylonglabelwiderthantags"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp open_with_long_query!(title) do
    AppReset.reset_view!()
    assert AppReset.wait_for_text?(@parent)
    Process.sleep(300)
    AppReset.click_todo!(title)
    uuid = AppReset.todo!(title).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "pressing #{inspect(title)} did not open it in the pane"

    assert AppReset.wait_for_on_screen?([:parent_pick_field])
    Process.sleep(300)
    AppReset.click_element_at!(:parent_pick_field)
    Process.sleep(300)
    Keyboard.type(@long_query)

    assert AppReset.wait_for_text?("Make subtask of — click"),
           "the long query listed no TODOs"

    assert poll(fn -> (offset_x(:parent_pick_field) || 0) > 0 end),
           "typing the long query never scrolled the field"
  end

  defp parent_uuid(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(Map.get(link, :kind)) == "subtask_of", do: Map.get(link, :uuid)
    end)
  end

  spex "Make subtask of… shows its start once emptied",
    description: "a long query, then Esc or a pick: the field's scroll is back to 0",
    tags: [:subtasks, :details] do
    scenario "Esc empties a long query" do
      given_ "a TODO open in the pane, a long query typed into make subtask of…", context do
        open_with_long_query!(@moved)
        {:ok, context}
      end

      when_ "Esc is pressed", context do
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_no_text?("Make subtask of — click"), "Esc left the list up"
        {:ok, context}
      end

      then_ "the empty field shows its start, where its hint is drawn", context do
        assert poll(fn -> offset_x(:parent_pick_field) == 0 end),
               "the emptied field is still scrolled " <>
                 "#{inspect(offset_x(:parent_pick_field))} px: its hint is off its left edge"

        AppReset.reset!()
        {:ok, context}
      end
    end

    scenario "Enter picks with a long query" do
      given_ "a TODO open in the pane, a long query typed into make subtask of…", context do
        open_with_long_query!(@moved)
        {:ok, context}
      end

      when_ "Enter takes the first row", context do
        Keyboard.chord(:key_enter)
        parent = AppReset.todo!(@parent).uuid

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @moved and parent_uuid(&1) == parent))
               end),
               "Enter did not move #{inspect(@moved)} under #{inspect(@parent)}"

        {:ok, context}
      end

      then_ "the empty field shows its start, where its hint is drawn", context do
        assert poll(fn -> offset_x(:parent_pick_field) == 0 end),
               "the emptied field is still scrolled " <>
                 "#{inspect(offset_x(:parent_pick_field))} px: its hint is off its left edge"

        AppReset.reset!()
        {:ok, context}
      end
    end

    # The details editor's Tags field was emptied the same way after a label
    # was Entered (B-245 was the dialog's twin).
    scenario "a long label Entered in the details editor's Tags" do
      given_ "a TODO's editor open, a label wider than Tags typed into it", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_todo!(@moved)
        uuid = AppReset.todo!(@moved).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end), "e opened no editor"
        Process.sleep(400)
        AppReset.focus_field!(:tag_editor)
        Keyboard.type(@long_label)

        assert poll(fn -> (offset_x(:tag_editor) || 0) > 0 end),
               "typing the long label never scrolled Tags"

        {:ok, context}
      end

      when_ "Enter adds it", context do
        Keyboard.chord(:key_enter)
        Process.sleep(300)
        {:ok, context}
      end

      then_ "the empty Tags field shows its start, where its caret is", context do
        assert poll(fn -> offset_x(:tag_editor) == 0 end),
               "the emptied Tags field is still scrolled " <>
                 "#{inspect(offset_x(:tag_editor))} px: its caret is off its left edge"

        Keyboard.chord(:key_esc)
        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  # As spex 143: a field's horizontal scroll, read from its process. Only
  # scene processes are asked: a `:sys` call to every process timed out.
  defp offset_x(id) do
    Process.list()
    |> Enum.filter(&scene?/1)
    |> Enum.find_value(fn pid ->
      try do
        case :sys.get_state(pid, 500) do
          %{assigns: %{state: %{id: ^id, scroll: %{offset_x: x}}}} -> x
          _ -> nil
        end
      catch
        _, _ -> nil
      end
    end)
  end

  defp scene?(pid) do
    case Process.info(pid, :dictionary) do
      {:dictionary, dict} -> Keyword.get(dict, :"$initial_call") == {Scenic.Scene, :init, 1}
      nil -> false
    end
  end

  defp poll(fun, tries \\ 20) do
    cond do
      fun.() -> true
      tries == 0 -> false
      true -> Process.sleep(100) && poll(fun, tries - 1)
    end
  end
end
