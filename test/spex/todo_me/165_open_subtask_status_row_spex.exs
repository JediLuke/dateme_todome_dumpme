defmodule TodoMe.OpenSubtaskStatusRowSpex do
  @moduledoc """
  An open subtask that is In progress or Blocked says so in the details
  pane's Subtasks list: its box's edge wears the status colour the list's
  accent bar gives that status, where an untriaged child keeps the plain
  border.

  QA B-260: after B-259 the rows told finished from open, but an In progress
  or Blocked child was drawn exactly like an untriaged one, so the parent's
  pane could not show which of its subtasks were under way or stuck.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Screenshot}

  @parent "Plan the cobalt expedition"
  @going "chart the cobalt route"
  @stuck "hire the cobalt guide"

  # `Theme.status_color/1` for "in_progress" and "blocked" (QA B-260).
  @in_progress_blue {100, 160, 220}
  @blocked_amber {214, 140, 106}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "An open subtask's box shows In progress and Blocked",
    description:
      "the pane's Subtasks rows edge an in-progress or blocked child's box in its status colour",
    tags: [:subtasks, :status, :details_pane] do
    scenario "one subtask in progress, one blocked, the parent opened" do
      given_ "a parent with an in-progress subtask and a blocked one", context do
        AppReset.reset!()
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)
        # Setup, not the gesture under test: spex 29 and 95 drive these.
        TodoStore.add_subtask(parent.uuid, @going)
        going = await_child!(parent.uuid, @going)
        TodoStore.add_subtask(parent.uuid, @stuck)
        stuck = await_child!(parent.uuid, @stuck)
        TodoStore.set_status(going.uuid, "in_progress")
        TodoStore.set_status(stuck.uuid, "blocked")

        assert AppReset.wait_for_todos(fn todos ->
                 status(todos, going.uuid) == "in_progress" and
                   status(todos, stuck.uuid) == "blocked"
               end),
               "the store never held one subtask in progress and one blocked"

        {:ok, Map.merge(context, %{parent: parent})}
      end

      when_ "the parent is opened by a click on its row", context do
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_todo!(@parent)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.parent.uuid)),
               "clicking #{@parent} did not open it"

        Probes.send_mouse_move(400, 900)
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the in-progress box is edged blue and the blocked one amber", context do
        {:ok, path} = Screenshot.take!("/tmp/spex165_pane.png", 100)

        assert hollow_box?(path, @in_progress_blue),
               "the in-progress subtask's box has no blue edge: it is drawn like an untriaged one"

        assert hollow_box?(path, @blocked_amber),
               "the blocked subtask's box has no amber edge: it is drawn like an untriaged one"

        {:ok, context}
      end
    end
  end

  # A box outline of one colour, 14-18 px a side, with a centre of another
  # colour, in the details pane's half of the window: a filled button fails
  # the centre test, a wider outline the run's end, a glyph the run's length.
  defp hollow_box?(path, {r0, g0, b0}) do
    {width, height, channels, pixels} = TodoMe.TestHelpers.Png.decode!(path)

    match? = fn x, y ->
      offset = (y * width + x) * channels
      r = :binary.at(pixels, offset)
      g = :binary.at(pixels, offset + 1)
      b = :binary.at(pixels, offset + 2)
      abs(r - r0) < 4 and abs(g - g0) < 4 and abs(b - b0) < 4
    end

    xs = div(width, 2)..(width - 24)
    ys = 110..(height - 24)

    Enum.any?(ys, fn y ->
      Enum.any?(xs, fn x ->
        match?.(x, y) and not match?.(x - 1, y) and not match?.(x, y - 1) and
          Enum.all?(0..13, &match?.(x + &1, y)) and Enum.all?(0..13, &match?.(x, y + &1)) and
          not match?.(x + 7, y + 7) and not match?.(x + 19, y)
      end)
    end)
  end

  defp await_child!(parent_uuid, title) do
    assert AppReset.wait_for_todos(fn todos ->
             Enum.any?(todos.all, fn todo ->
               todo.title == title and
                 Enum.any?(
                   todo.links || [],
                   &(&1.kind == "subtask_of" and &1.uuid == parent_uuid)
                 )
             end)
           end),
           "#{title} was never created under #{parent_uuid}"

    Enum.find(AppReset.todos().all, &(&1.title == title))
  end

  defp status(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      nil -> :missing
      todo -> todo.status
    end
  end
end
