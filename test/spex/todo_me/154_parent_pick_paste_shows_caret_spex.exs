defmodule TodoMe.ParentPickPasteShowsCaretSpex do
  @moduledoc """
  Two lines pasted into the details pane's "↳ make subtask of…" become one
  query (B-197), and the field shows its end, where the caret is, as typing
  the same text would.

  From QA B-253 (B-252's note): the flattened text went in with a plain text
  put, which moves the caret but not the scroll, so a query wider than the
  field showed its start, the caret off its right edge. As spex 153, the
  field's scroll is read from its process.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @moved "Old idea"
  # 45 characters of 12 px mono once flat, about 324 px: wider than 260.
  @two_lines "plan cobalt expedition\nplan cobalt expedition"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A long two-line paste into make subtask of… shows its caret",
    description: "the flattened query is scrolled to its end",
    tags: [:subtasks, :details, :clipboard] do
    scenario "two lines wider than the field, pasted with Ctrl+V" do
      given_ "a TODO open in the pane and the clipboard holding two lines", context do
        clipboard = ScenicWidgets.Clipboard.adapter()
        previous = clipboard.paste()
        :ok = clipboard.copy(@two_lines)

        assert Enum.any?(1..40, fn _ ->
                 clipboard.paste() == {:ok, @two_lines} or (Process.sleep(50) && false)
               end),
               "the clipboard never held the two lines"

        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@moved)
        Process.sleep(300)
        AppReset.click_todo!(@moved)
        uuid = AppReset.todo!(@moved).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        assert AppReset.wait_for_on_screen?([:parent_pick_field])
        Process.sleep(300)
        AppReset.click_element_at!(:parent_pick_field)
        Process.sleep(300)
        {:ok, Map.merge(context, %{previous: previous, clipboard: clipboard})}
      end

      when_ "they are pasted with Ctrl+V", context do
        Keyboard.chord(:key_v, [:ctrl])

        assert AppReset.wait_for_text?("Make subtask of — click"),
               "the pasted query listed no TODOs"

        {:ok, context}
      end

      then_ "the field is scrolled to its end, where the caret is", context do
        assert poll(fn -> (offset_x(:parent_pick_field) || 0) > 0 end),
               "the pasted query shows its start (scroll " <>
                 "#{inspect(offset_x(:parent_pick_field))} px): the caret is off its right edge"

        Keyboard.chord(:key_esc)

        case context.previous do
          {:ok, text} -> context.clipboard.copy(text)
          _nothing -> :ok
        end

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
