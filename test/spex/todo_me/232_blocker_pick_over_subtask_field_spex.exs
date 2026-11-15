defmodule TodoMe.BlockerPickOverSubtaskFieldSpex do
  @moduledoc """
  A press on a "+ blocked by…" candidate drawn over "+ add a subtask…"
  makes the link and nothing else: the subtask field under it does not get
  the keyboard.

  From QA B-344 (shift 20261017-130001, C-19 pass 2, mouse only): in a
  1000×800 window the blocked-by field has its own row under the subtask
  row, and four candidates reach up over "+ add a subtask…". Contrib's
  TextField takes every press and checks only its own bounds, so the one
  press that picked the blocker also focused the field: the next `j` and
  space were typed into it and the pane turned "unsaved".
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

  defp blocker_uuids(title) do
    case AppReset.todo!(title) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  spex "A blocked-by pick over the subtask field leaves that field alone",
    description: "the press picks the blocker; the keyboard does not go to + add a subtask…",
    tags: [:links, :details, :focus, :mouse, :resize] do
    scenario "a 1000×800 window, the top candidate drawn over \"+ add a subtask…\"" do
      given_ "four Garden TODOs and \"gar\" typed in Water the plants' blocked by…",
             context do
        ViewportResizer.resize(1000, 800)
        Process.sleep(900)
        AppReset.reset!()

        # Setup, not the gesture under test: four candidates to stack up,
        # after the fixture under Default so Water stays on the first row.
        TodoStore.set_sort(:default)
        for title <- @gardens, do: TodoStore.create_todo(%{title: title})

        assert AppReset.wait_for_todos(fn _todos ->
                 titles = Enum.map(AppReset.todos().all, & &1.title)
                 Enum.all?(@gardens, &(&1 in titles))
               end)

        waiting = AppReset.todo!(@waiting)
        # The new rows re-sort the list; let it settle before aiming at a row.
        Process.sleep(1_000)
        assert AppReset.wait_for_text?(@waiting)
        AppReset.click_todo!(@waiting)

        assert AppReset.wait_for_view(&(&1.selected_uuid == waiting.uuid)),
               "the TODO did not open"

        assert AppReset.wait_for_on_screen?([:blocker_pick_field])
        Process.sleep(300)
        # The field's top-left on screen (a component registers its origin).
        {fx, fy} = screen_point!(:subtask_field)

        AppReset.click_element_at!(:blocker_pick_field)
        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick))
        Process.sleep(200)
        Keyboard.type("gar")
        assert AppReset.wait_for_on_screen?([:blocker_pick_3]), "\"gar\" listed under four TODOs"
        Process.sleep(300)

        # The geometry the bug needs: the top candidate lies over the field.
        {rx, ry} = screen_point!(:blocker_pick_0)

        assert rx > fx and rx < fx + 230 and ry > fy and ry < fy + 32,
               "the candidate at #{inspect({rx, ry})} is not over the field at #{inspect({fx, fy})}"

        {:ok, Map.merge(context, %{point: {rx, ry}, waiting: waiting})}
      end

      when_ "the top candidate is pressed once", context do
        {x, y} = context.point
        Probes.click(x, y)
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the link is made and the subtask field did not take the keyboard", context do
        assert AppReset.wait_for_todos(fn _todos -> length(blocker_uuids(@waiting)) == 1 end),
               "no blocked-by link was made"

        view = AppReset.view()
        refute view.focus == :subtask, "the press also focused \"+ add a subtask…\""

        Keyboard.type("j")
        Process.sleep(400)
        refute AppReset.view().pane_unsaved?, "\"j\" was typed into \"+ add a subtask…\""
        {:ok, context}
      end
    end
  end
end
