defmodule TodoMe.DoubleClickDialogButtonsSpex do
  @moduledoc """
  A double-click on the New TODO dialog's Create or Cancel answers once and
  goes no further: the dialog closes under the pointer, and the second
  press is the double-click's tail, not a press on the list row the dialog
  covered.

  From QA B-333 (shift 20261017-073001, P2-03 pass 2, mouse only): Create
  and Cancel closed the dialog on the first press, and the second press
  landed on the row behind them, which opened that TODO's details pane.
  Same family as B-332 (the confirms' answers). The details editor's Save
  and Cancel did the same in a 1280-wide window, where "+ blocked by…"
  lies under both: the second press took the keyboard there. Real presses
  60 ms apart; asserted against the stores.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  @title "Made by a double-click"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  defp screen_centre!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  defp double_click({x, y}) do
    Probes.click(x, y)
    Process.sleep(60)
    Probes.click(x, y)
    Process.sleep(900)
  end

  # 30 filler rows put a list row under the dialog's buttons.
  defp open_dialog_over_rows!(context) do
    MemexSeeder.reset_with_bulk!(30)
    AppReset.reset_view!()
    assert AppReset.wait_for_view(&(&1.selected_uuid == nil))
    assert AppReset.wait_for_text?("Bulk row 001")
    Process.sleep(300)
    before = length(AppReset.todos().all)
    AppReset.click_element_at!(:new_todo)

    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)),
           "New TODO did not open the dialog"

    assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
    Process.sleep(200)
    Keyboard.type(@title)
    assert AppReset.wait_for_text?(@title), "the title did not reach the dialog"
    Process.sleep(200)
    Map.put(context, :before, before)
  end

  defp assert_nothing_opened! do
    view = AppReset.view()
    assert view.dialog == nil, "the dialog is still open"

    assert view.selected_uuid == nil,
           "the second press opened the TODO behind the dialog: #{inspect(view.selected_uuid)}"
  end

  spex "A double-clicked Create or Cancel opens nothing behind the dialog",
    description: "the button holds the pointer; the list row it covered gets no press",
    tags: [:create, :double_click, :mouse] do
    scenario "Create, double-clicked over the list" do
      given_ "the New TODO dialog over a long list, a title typed", context do
        context = open_dialog_over_rows!(context)
        {:ok, Map.put(context, :point, screen_centre!(:create_todo))}
      end

      when_ "Create is double-clicked", context do
        double_click(context.point)
        {:ok, context}
      end

      then_ "one TODO is made and no TODO opened under the pointer", context do
        assert AppReset.wait_for_todos(&(length(&1.all) == context.before + 1)),
               "Create did not make one TODO"

        assert Enum.count(AppReset.todos().all, &(&1.title == @title)) == 1
        assert_nothing_opened!()
        {:ok, context}
      end
    end

    scenario "Cancel, double-clicked over the list" do
      given_ "the New TODO dialog over a long list, a title typed", context do
        context = open_dialog_over_rows!(context)
        {:ok, Map.put(context, :point, screen_centre!(:cancel_todo))}
      end

      when_ "Cancel is double-clicked", context do
        double_click(context.point)
        {:ok, context}
      end

      then_ "nothing is made and no TODO opened under the pointer", context do
        assert AppReset.wait_for_view(&(&1.dialog == nil)), "Cancel did not close the dialog"
        assert length(AppReset.todos().all) == context.before, "Cancel made a TODO"
        assert_nothing_opened!()
        {:ok, context}
      end
    end

    scenario "the details editor's Save, double-clicked in a 1280×800 window" do
      given_ "a TODO open in the editor, its title changed", context do
        AppReset.reset!()
        ViewportResizer.resize(1280, 800)
        Process.sleep(800)
        AppReset.reset_view!()
        todo = AppReset.todo!("Read Widgex guide")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid))
        Process.sleep(400)
        AppReset.click_element_at!(:edit_todo)
        assert AppReset.wait_for_view(& &1.editing?), "Edit did not open the editor"
        Process.sleep(500)
        Keyboard.type(" again")
        Process.sleep(400)
        {:ok, Map.merge(context, %{uuid: todo.uuid, point: screen_centre!(:save_todo)})}
      end

      when_ "Save is double-clicked", context do
        double_click(context.point)
        {:ok, context}
      end

      then_ "the title is saved and the keyboard went to no field under Save", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.uuid and &1.title =~ " again"))
               end),
               "Save did not save the title"

        assert AppReset.wait_for_view(&(not &1.editing?)), "the editor is still open"
        view = AppReset.view()

        assert view.focus not in [:blocker_pick, :parent_pick, :subtask],
               "the second press took the keyboard to a pane field: #{inspect(view.focus)}"

        {:ok, context}
      end
    end
  end
end
