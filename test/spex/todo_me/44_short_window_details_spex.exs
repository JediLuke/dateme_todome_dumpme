defmodule TodoMe.ShortWindowDetailsSpex do
  @moduledoc """
  The details pane in a short window: its sections stack instead of
  overlapping, and every control that is drawn can be clicked.

  From QA B-035 (shift 20261013-120001): the Subtasks and History sections
  were anchored to the bottom of the pane and the rest to the top, so below
  ≈690px they crossed. At 800×500 the subtask field sat on top of Status and
  took its clicks: Status could not be changed by mouse at all.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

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

  spex "Details pane in a short window",
    description: "sections stack; nothing covers Status",
    tags: [:details, :resize] do
    scenario "Status at 800×500" do
      when_ "the window is 800×500 and a TODO is open", context do
        ViewportResizer.resize(800, 500)
        Process.sleep(900)
        AppReset.reset!()
        AppReset.reset_view!()
        todo = AppReset.todo!("Old idea")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "In progress is chosen from the Status list by mouse", context do
        # Untriaged, In progress, Blocked, Done, Cancelled
        AppReset.choose_option!(:status_select, 1)
        {:ok, context}
      end

      then_ "the status is saved and the click never reached a text field", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && todo.status == "in_progress"
               end)

        assert AppReset.view().focus != :subtask
        {:ok, context}
      end
    end

    scenario "subtasks at a medium height" do
      when_ "the window is 800×720 and a subtask is typed into the field", context do
        ViewportResizer.resize(800, 720)
        Process.sleep(900)
        AppReset.reset!()
        AppReset.reset_view!()
        parent = AppReset.todo!("Old idea")
        AppReset.click_todo!(parent.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == parent.uuid end)
        Process.sleep(400)
        AppReset.focus_point!(subtask_field_point(800))
        Process.sleep(300)
        Keyboard.type("revisit it")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, Map.put(context, :parent, parent)}
      end

      then_ "the subtask is created under the open TODO", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, fn todo ->
                   todo.title == "revisit it" and
                     Enum.any?(todo.links || [], &(&1.uuid == context.parent.uuid))
                 end)
               end)

        {:ok, context}
      end
    end

    # QA B-159: History is the first section a short window drops (B-035),
    # and it went without a word, while dropped subtasks are named.
    scenario "a window too short for History says so" do
      when_ "the window is 1000×700 and a TODO is opened", context do
        ViewportResizer.resize(1000, 700)
        Process.sleep(900)
        AppReset.reset!()
        AppReset.reset_view!()
        todo = AppReset.todo!("Old idea")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        {:ok, context}
      end

      then_ "the subtasks show, and a muted note says History is hidden", context do
        assert AppReset.wait_for_text?("Subtasks")
        assert AppReset.wait_for_text?("history hidden: window too short")
        refute "History" in ScenicMcp.Query.rendered_text_list()
        {:ok, context}
      end
    end
  end

  # As spex 33: the field's origin may come back in the pane's coordinates.
  # The width is passed in: a reshape event re-lays the app out but leaves
  # `ViewPort.info/1` reporting the window's real size.
  defp subtask_field_point(w) do
    {x, y} = AppReset.element_origin!(:subtask_field)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 16}
  end
end
