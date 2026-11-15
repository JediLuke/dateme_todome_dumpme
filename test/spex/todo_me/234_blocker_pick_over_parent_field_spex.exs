defmodule TodoMe.BlockerPickOverParentFieldSpex do
  @moduledoc """
  A press on a "+ blocked by…" candidate drawn over "↳ make subtask of…"
  makes the link and nothing else, and a press on a field *beside* the
  open box still gives that field the keyboard.

  From QA B-346 (shift 20261017-133001, pass 2 on the pane's pickers in a
  short window): at 1280×700 the blocked-by box rises over "↳ make
  subtask of…", and the press that picked the blocker also focused that
  field, so the next `j` was typed into it. B-344's guard covered only
  "+ add a subtask…", and refused every press on it while the box was up,
  even one beside the box: its typing went to "+ blocked by…".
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

  spex "A blocked-by pick over make subtask of… leaves that field alone",
    description: "the press picks the blocker; a press beside the box still focuses its field",
    tags: [:links, :details, :focus, :mouse, :resize] do
    scenario "a 1280×700 window, the bottom candidate drawn over \"↳ make subtask of…\"" do
      given_ "four Garden TODOs and \"gar\" typed in Water the plants' blocked by…",
             context do
        ViewportResizer.resize(1280, 700)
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
        {fx, fy} = screen_point!(:parent_pick_field)

        AppReset.click_element_at!(:blocker_pick_field)
        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick))
        Process.sleep(200)
        Keyboard.type("gar")
        assert AppReset.wait_for_on_screen?([:blocker_pick_3]), "\"gar\" listed under four TODOs"
        Process.sleep(300)

        # The geometry the bug needs: the bottom candidate lies over the field.
        {rx, ry} = screen_point!(:blocker_pick_3)

        assert rx > fx and rx < fx + 200 and ry > fy and ry < fy + 32,
               "the candidate at #{inspect({rx, ry})} is not over the field at #{inspect({fx, fy})}"

        {:ok, Map.merge(context, %{point: {rx, ry}, waiting: waiting})}
      end

      when_ "the bottom candidate is pressed once", context do
        {x, y} = context.point
        Probes.click(x, y)
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the link is made and make subtask of… did not take the keyboard", context do
        assert AppReset.wait_for_todos(fn _todos -> length(blocker_uuids(@waiting)) == 1 end),
               "no blocked-by link was made"

        refute AppReset.view().focus == :parent_pick,
               "the press also focused \"↳ make subtask of…\""

        Keyboard.type("j")
        Process.sleep(400)

        refute AppReset.view().focus == :parent_pick,
               "\"j\" was typed into \"↳ make subtask of…\""

        {:ok, context}
      end

      then_ "with the box up again, a press on + add a subtask… beside it takes the keyboard",
            context do
        AppReset.click_element_at!(:blocker_pick_field)
        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick))
        # The first listing's ids stay registered after its box closed (a
        # dropped primitive's semantic entry is never removed), so only the
        # box's heading shows this listing is drawn: the press below raced
        # the box under load (QA B-407).
        assert AppReset.wait_for_no_text?("Blocked by — click"), "the first box never closed"
        Process.sleep(200)
        Keyboard.type("gar")

        assert AppReset.wait_for_text_matching?(~r/^Blocked by \x{2014} click$/u),
               "\"gar\" listed nothing"

        Process.sleep(300)

        # Clear of the box: the field's left end, its middle row.
        {sx, sy} = screen_point!(:subtask_field)
        Probes.click(sx + 40, sy + 8)

        assert AppReset.wait_for_view(&(&1.focus == :subtask)),
               "a press on + add a subtask… beside the box was refused"

        Process.sleep(200)
        Keyboard.type("xy")
        Process.sleep(400)
        assert AppReset.view().pane_unsaved?, "\"xy\" did not reach + add a subtask…"
        {:ok, context}
      end
    end
  end
end
