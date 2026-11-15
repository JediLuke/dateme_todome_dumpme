defmodule TodoMe.SettledFieldPressThenSearchSpex do
  @moduledoc """
  While the "+ blocked by…" box is up, a press on "+ add a subtask…" waits
  120 ms to learn whether the box was pressed too (B-344, B-346). A press
  on the search bar inside that wait keeps the keyboard, and what you type
  then searches.

  From QA B-428 (shift 20261018-221001; B-427's leftover lead): the settle
  granted the subtask field the keyboard without asking whether anything
  had taken it since, so the search text went into "+ add a subtask…"
  (Enter there would have added it as a subtask). On a busy machine the
  window is the pane's lag, not 120 ms. Typed with real key presses; the
  fields and the bar are pressed by mouse.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @waiting "Water the plants"
  @gardens ["Garden bed one", "Garden bed two", "Garden bed three", "Garden bed four"]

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

  spex "A field press still settling hands nothing over once the search bar has the keys",
    description: "+ add a subtask… pressed beside the blocked-by box, then the search bar",
    tags: [:links, :details, :subtasks, :search, :focus, :mouse, :race] do
    scenario "a 1280×700 window, Water the plants open, gar typed into + blocked by…" do
      given_ "Water the plants open with four Garden TODOs listed in the box", context do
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
        search = screen_point!(:search_field)

        Probes.click(bx + 40, by + 8)
        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick)), "+ blocked by… refused"
        Process.sleep(200)
        Keyboard.type("gar")
        assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "typing gar listed no TODOs"
        Process.sleep(300)

        {:ok,
         Map.merge(context, %{
           subtask: {sx + 40, sy + 8},
           search: search,
           uuid: waiting.uuid,
           links: waiting.links
         })}
      end

      when_ "+ add a subtask… is pressed, the search bar 40 ms later, and water typed",
            context do
        {sx, sy} = context.subtask
        {qx, qy} = context.search
        Probes.click(sx, sy)
        Process.sleep(40)
        Probes.click(qx, qy)
        Process.sleep(600)
        Keyboard.type("water")
        {:ok, context}
      end

      then_ "the search reads water, the bar keeps the keys and the TODO is unchanged",
            context do
        assert AppReset.wait_for_todos(&(&1.search == "water")),
               "the search reads #{inspect(AppReset.todos().search)} and focus is " <>
                 "#{inspect(AppReset.view().focus)}: the subtask field took the keyboard"

        Process.sleep(300)
        assert AppReset.view().focus == :search
        assert AppReset.todo!(@waiting).links == context.links
        {:ok, context}
      end
    end
  end
end
