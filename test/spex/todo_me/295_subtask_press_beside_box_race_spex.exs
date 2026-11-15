defmodule TodoMe.SubtaskPressBesideBoxRaceSpex do
  @moduledoc """
  A press on "+ add a subtask…" while the "+ blocked by…" box is up gives
  the subtask field the keyboard every time, however busy the pane is.

  From QA B-407 (shift 20261018-130001, by trace): the press also hits the
  root's background, whose keep-typing makes the pane schedule
  `:open_held`. That timer read the pane's stale snapshot (focus `:list`,
  a blocker query typed) and handed "+ blocked by…" the keyboard. The
  field's own settle schedules a timer of the same length, so the order of
  the two in the pane's mailbox decided where the next key went: about one
  press in ten made right after typing lost it.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @waiting "Water the plants"
  @gardens ["Garden bed one", "Garden bed two", "Garden bed three", "Garden bed four"]
  @tries 24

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

  defp screen_point!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  # Where the keyboard is once both of the press's timers have run.
  defp settled_focus do
    AppReset.wait_for_view(&(&1.focus == :subtask), 1_500)
    Process.sleep(450)
    AppReset.view().focus
  end

  spex "A press beside the blocked-by box never loses the keyboard to it",
    description: "presses on + add a subtask… right after typing a blocker query, in a loop",
    tags: [:links, :details, :focus, :mouse, :race] do
    scenario "a 1280×700 window, Water the plants open, four Garden TODOs to list" do
      given_ "Water the plants open and both fields on screen", context do
        ViewportResizer.resize(1280, 700)
        Process.sleep(900)
        AppReset.reset!()

        # Setup, not the gesture under test: candidates for "gar".
        TodoStore.set_sort(:default)
        for title <- @gardens, do: TodoStore.create_todo(%{title: title})

        assert AppReset.wait_for_todos(fn _todos ->
                 titles = Enum.map(AppReset.todos().all, & &1.title)
                 Enum.all?(@gardens, &(&1 in titles))
               end)

        waiting = AppReset.todo!(@waiting)
        Process.sleep(1_000)
        assert AppReset.wait_for_text?(@waiting)
        AppReset.click_todo!(@waiting)

        assert AppReset.wait_for_view(&(&1.selected_uuid == waiting.uuid)),
               "the TODO did not open"

        assert AppReset.wait_for_on_screen?([:blocker_pick_field])
        Process.sleep(300)
        {bx, by} = screen_point!(:blocker_pick_field)
        {sx, sy} = screen_point!(:subtask_field)
        {:ok, Map.merge(context, %{blocker: {bx + 40, by + 8}, subtask: {sx + 40, sy + 8}})}
      end

      when_ "#{@tries} times: \"gar\" typed in + blocked by…, then at once a press on + add a subtask…",
            context do
        {bx, by} = context.blocker
        {sx, sy} = context.subtask

        focuses =
          for _try <- 1..@tries do
            Probes.click(bx, by)
            assert AppReset.wait_for_view(&(&1.focus == :blocker_pick)), "+ blocked by… refused"
            Process.sleep(200)
            # Each try types onto an empty field, so "gar" lists the four.
            Keyboard.chord(:key_a, [:ctrl])
            Keyboard.chord(:key_backspace)
            Keyboard.type("gar")
            Probes.click(sx, sy)
            settled_focus()
          end

        {:ok, Map.put(context, :focuses, focuses)}
      end

      then_ "every press left the keyboard with + add a subtask…", context do
        lost = Enum.count(context.focuses, &(&1 != :subtask))

        assert lost == 0,
               "#{lost} of #{@tries} presses lost the keyboard: #{inspect(Enum.frequencies(context.focuses))}"

        {:ok, context}
      end
    end
  end
end
