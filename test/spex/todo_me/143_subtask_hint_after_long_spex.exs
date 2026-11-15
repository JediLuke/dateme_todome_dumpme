defmodule TodoMe.SubtaskHintAfterLongSpex do
  @moduledoc """
  QA B-244 (shift 20261015-200001): after a subtask wider than the field was
  Entered, the empty "+ add a subtask…" field drew blank on every TODO until
  a restart. Clearing the field kept the horizontal scroll the long title
  had left, so the hint sat off the field's left edge, clipped.

  Scenic's text table reports a text's own translate, not where its scrolled
  group put it, so the hint's text is "there" either way. The spex reads the
  field's scroll instead: a field showing its start has an offset of 0. The
  process is found by its `id`, without naming the widget's modules.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @long "A long subtask title that is wider than the field box"
  @long_tag "averyverylongtagnamethatoverflowsthebox"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    # As spex 02: a publish during the tools bar's boot kills its dropdowns.
    Process.sleep(3_000)
    AppReset.reset!()
    :ok
  end

  spex "The subtask field keeps its hint after a long subtask",
    description: "Enter a wide subtask, open another TODO: the field shows its start",
    tags: [:details, :subtasks, :mouse] do
    scenario "a long subtask Entered, then another TODO opened" do
      given_ "Plan the cobalt expedition open, and a long subtask typed and Entered", context do
        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        assert AppReset.wait_for_todos(fn todos -> todos.sort == :default end)

        Process.sleep(300)
        AppReset.click_todo!("Plan the cobalt expedition")
        uuid = AppReset.todo!("Plan the cobalt expedition").uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))

        Process.sleep(400)
        AppReset.focus_point!(subtask_field_point())
        Process.sleep(300)
        Keyboard.type(@long)

        assert poll(fn -> (x = offset_x(:subtask_field)) && x > 0 end),
               "the long title did not scroll the field"

        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @long))
               end),
               "Enter in the subtask field made no subtask"

        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      when_ "Water the plants is opened from the list", context do
        Process.sleep(400)
        AppReset.click_todo!("Water the plants")
        uuid = AppReset.todo!("Water the plants").uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        {:ok, context}
      end

      then_ "the empty field shows its start, where the hint is drawn", context do
        assert poll(fn -> offset_x(:subtask_field) == 0 end),
               "the empty subtask field is still scrolled #{offset_x(:subtask_field)} px: its hint is clipped"

        assert AppReset.wait_for_text?("+ add a subtask…")
        AppReset.reset!()
        {:ok, context}
      end
    end

    # QA B-245: the dialog's Tags field, cleared the same way, hid its caret.
    scenario "a long tag added in the New TODO dialog" do
      given_ "the New TODO dialog, a long tag typed into Tags", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "n opened no dialog"
        assert AppReset.wait_for_on_screen?([:create_todo]), "the dialog is not on screen"

        AppReset.focus_field!(:tag_field)
        Keyboard.type(@long_tag)

        assert poll(fn -> (x = offset_x(:tag_field)) && x > 0 end),
               "the long tag did not scroll the field"

        {:ok, context}
      end

      when_ "Enter adds it", context do
        Keyboard.chord(:key_enter)
        assert AppReset.wait_for_text?(@long_tag), "Enter added no tag chip"
        {:ok, context}
      end

      then_ "the empty field shows its start, where its caret is", context do
        assert poll(fn -> offset_x(:tag_field) == 0 end),
               "the empty Tags field is still scrolled #{offset_x(:tag_field)} px: " <>
                 "its caret is off its left edge"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  # A field's horizontal scroll, read from its process. Only scene
  # processes are asked: a `:sys` call to every process timed the spex out.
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

  # As spex 45: the field's registered origin is pane-local until the pane
  # has been placed once.
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 16}
  end
end
