defmodule TodoMe.DoubleClickBlockerPickSpex do
  @moduledoc """
  A double-click on a "+ blocked by…" candidate makes the link and leaves
  History on its newest page, as a click does.

  From QA B-327 (shift 20261017-062001, P2-03 pass 2, mouse only): in a
  frame under about 1060 px wide the field has its own row above the foot
  and its candidates are drawn over History's last lines. The first press
  picked the blocker and the box went; the second press landed on History's
  "+ N earlier" under it and paged History back, so the line saying the
  link was made was hidden behind "N newer". Same family as B-323/B-326.
  Real presses 60 ms apart.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @waiting "Water the plants"
  @blocker "Plan the cobalt expedition"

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

  defp blocker_uuids(title) do
    case AppReset.todo!(title) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  spex "A double-clicked blocked by… candidate leaves History alone",
    description: "the second press does not page History back over the new line",
    tags: [:links, :details, :double_click, :mouse, :resize] do
    scenario "a 1000×800 window, the candidate drawn over \"+ N earlier\"" do
      given_ "a TODO with five History lines open, \"cobalt\" typed in blocked by…",
             context do
        ViewportResizer.resize(1000, 800)
        Process.sleep(900)
        AppReset.reset!()
        waiting = AppReset.todo!(@waiting)

        # Setup, not the gesture under test: History needs a second page.
        for priority <- [2, 3, 4, 1] do
          TodoStore.set_priority(waiting.uuid, priority)
          Process.sleep(150)
        end

        assert AppReset.wait_for_todos(fn _todos ->
                 AppReset.priority_of(AppReset.todo!(@waiting)) == 1
               end)

        assert AppReset.wait_for_text?(@waiting)
        Process.sleep(300)
        AppReset.click_todo!(@waiting)

        assert AppReset.wait_for_view(&(&1.selected_uuid == waiting.uuid)),
               "the TODO did not open"

        assert AppReset.wait_for_on_screen?([:history_earlier]), "History has no second page"
        assert AppReset.wait_for_on_screen?([:blocker_pick_field])
        Process.sleep(300)
        # "+ N earlier"'s centre on screen. Registered bounds are the pane's
        # own coordinates; a hover goes through the whole transform chain.
        point = screen_centre!(:history_earlier)

        AppReset.click_element_at!(:blocker_pick_field)
        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick))
        Process.sleep(200)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "\"cobalt\" listed no TODO"
        Process.sleep(300)

        # The geometry the bug needs: the candidate row covers the link.
        {rx, ry} = screen_centre!(:blocker_pick_0)
        {px, py} = point

        assert abs(px - rx) < 100 and abs(py - ry) < 11,
               "the candidate at #{inspect({rx, ry})} does not cover #{inspect(point)}"

        {:ok, Map.merge(context, %{point: point, blocker: AppReset.todo!(@blocker)})}
      end

      when_ "the candidate is double-clicked", context do
        {x, y} = context.point
        Probes.click(x, y)
        Process.sleep(60)
        Probes.click(x, y)
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the link is made and History still shows its newest line", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 blocker_uuids(@waiting) == [context.blocker.uuid]
               end),
               "the pick linked nothing: #{inspect(blocker_uuids(@waiting))}"

        assert AppReset.wait_for_text_matching?(~r/Blocked by: \+ "Plan the cobalt/),
               "History hides the new line; drawn: " <>
                 inspect(
                   Enum.filter(
                     ScenicMcp.Query.rendered_text_list(),
                     &(&1 =~ ~r/newer|earlier|Priority:|Blocked by/)
                   )
                 )

        refute Enum.any?(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^\d+ newer$/)),
               "the second press paged History back"

        {:ok, context}
      end
    end
  end
end
