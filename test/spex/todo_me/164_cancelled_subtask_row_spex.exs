defmodule TodoMe.CancelledSubtaskRowSpex do
  @moduledoc """
  A cancelled subtask is drawn as finished in the details pane's Subtasks
  list: its box is filled with the cancelled grey, not left empty like an
  open one.

  QA B-259: B-167 (Q-029) took cancelled children out of "N of M done" but
  left their rows drawn exactly like open ones, so the pane read "1 of 1
  done" over a row that looked open.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Screenshot}

  @parent "Plan the cobalt expedition"
  @done "packed the cobalt crate"
  @cancelled "drop the cobalt crate"

  # `Theme.status_color/1`: the box fills a 14 px square (QA B-259).
  @done_green {127, 185, 138}
  @cancelled_grey {106, 110, 126}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A cancelled subtask looks finished in the pane",
    description: "the pane's Subtasks rows fill a cancelled child's box with the cancelled grey",
    tags: [:subtasks, :status, :details_pane] do
    scenario "one subtask done, one cancelled, the parent opened" do
      given_ "a parent with a done subtask and a cancelled one", context do
        AppReset.reset!()
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)
        # Setup, not the gesture under test: spex 29 and 95 drive these.
        TodoStore.add_subtask(parent.uuid, @done)
        done = await_child!(parent.uuid, @done)
        TodoStore.add_subtask(parent.uuid, @cancelled)
        cancelled = await_child!(parent.uuid, @cancelled)
        TodoStore.set_status(done.uuid, "done")
        TodoStore.set_status(cancelled.uuid, "cancelled")

        assert AppReset.wait_for_todos(fn todos ->
                 status(todos, done.uuid) == "done" and
                   status(todos, cancelled.uuid) == "cancelled"
               end),
               "the store never held one subtask done and one cancelled"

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

      then_ "the done box is green and the cancelled box is grey", context do
        {:ok, path} = Screenshot.take!("/tmp/spex164_pane.png", 100)

        # The probe must find the done child's box before its silence about
        # the cancelled one means anything.
        assert box_present?(path, @done_green),
               "the probe found no green done box in the pane's Subtasks rows"

        assert box_present?(path, @cancelled_grey),
               "the cancelled subtask's box is not filled with the cancelled grey: " <>
                 "it is drawn like an open subtask"

        {:ok, context}
      end
    end
  end

  # A 10×10 block of one colour in the details pane's half of the window: a
  # glyph's anti-aliased edge never fills one.
  defp box_present?(path, {r0, g0, b0}) do
    {width, height, channels, pixels} = TodoMe.TestHelpers.Png.decode!(path)

    match? = fn x, y ->
      offset = (y * width + x) * channels
      <<_skip::binary-size(^offset), r, g, b, _rest::binary>> = pixels
      abs(r - r0) < 4 and abs(g - g0) < 4 and abs(b - b0) < 4
    end

    xs = div(width, 2)..(width - 12)//2
    ys = 110..(height - 12)//2

    Enum.any?(ys, fn y ->
      Enum.any?(xs, fn x ->
        match?.(x, y) and
          Enum.all?(0..9, fn dy -> Enum.all?(0..9, fn dx -> match?.(x + dx, y + dy) end) end)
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
