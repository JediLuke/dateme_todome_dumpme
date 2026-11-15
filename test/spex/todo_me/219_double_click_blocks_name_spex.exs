defmodule TodoMe.DoubleClickBlocksNameSpex do
  @moduledoc """
  A double-click on a name in a blocker's "Blocks" line opens that TODO and
  keeps its link, as a click does.

  From QA B-328 (shift 20261017-062001, P2-03 pass 2, mouse only): the
  first press opened the waiting TODO, whose pane draws "Blocked by
  <blocker> ×" on the same line, with the × under the pointer, so the
  second press removed the link it had just followed. Same family as
  B-323/B-326/B-327. Real presses 60 ms apart; asserted against the stores.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @blocker "Read Widgex guide"
  # Long enough that its name in "Blocks" reaches over where its own pane
  # draws the blocker's × (the font is monospaced).
  @waiting "Pay the electricity bill"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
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

  spex "A double-clicked Blocks name keeps the link it follows",
    description: "the second press does not press the × the new pane draws under it",
    tags: [:links, :details, :double_click, :mouse] do
    scenario "the waiting TODO's × lies under its name in the blocker's pane" do
      given_ "\"#{@waiting}\" blocked by \"#{@blocker}\", the blocker open", context do
        AppReset.reset!()
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)

        # Setup, not the gesture under test (the picker has spex 182).
        TodoStore.add_blocker(waiting.uuid, blocker.uuid)

        assert AppReset.wait_for_todos(fn _ -> blocker_uuids(@waiting) == [blocker.uuid] end),
               "the link was never stored"

        # Where the waiting TODO's pane draws the blocker's ×.
        assert AppReset.wait_for_text?(@waiting)
        Process.sleep(300)
        AppReset.click_todo!(@waiting)
        assert AppReset.wait_for_view(&(&1.selected_uuid == waiting.uuid))
        assert AppReset.wait_for_on_screen?([inspect({:blocker_remove, blocker.uuid})])
        Process.sleep(400)
        {x, y} = screen_centre!(inspect({:blocker_remove, blocker.uuid}))

        AppReset.click_todo!(@blocker)
        assert AppReset.wait_for_view(&(&1.selected_uuid == blocker.uuid))
        assert AppReset.wait_for_text_matching?(~r/^Blocks$/), "no \"Blocks\" line"
        Process.sleep(400)
        {nx, ny} = screen_centre!(inspect({:blocks_open, waiting.uuid}))

        # The name, 24 characters of about 7 px, covers the × point.
        assert abs(ny - y) < 6 and abs(nx - x) < 80,
               "the name at #{inspect({nx, ny})} does not cover the × at #{inspect({x, y})}"

        {:ok, Map.merge(context, %{waiting: waiting, blocker: blocker, point: {x, y}})}
      end

      when_ "the name is double-clicked over that point", context do
        {x, y} = context.point
        Probes.click(x, y)
        Process.sleep(60)
        Probes.click(x, y)
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the waiting TODO is open and still blocked", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.waiting.uuid)),
               "the pane is on #{inspect(AppReset.view().selected_uuid)}"

        assert blocker_uuids(@waiting) == [context.blocker.uuid],
               "the second press removed the link: #{inspect(blocker_uuids(@waiting))}"

        {:ok, context}
      end

      when_ "the same point is pressed once more, later", context do
        {x, y} = context.point
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "that press is the × (the geometry was real), and removes the link", context do
        assert AppReset.wait_for_todos(fn _ -> blocker_uuids(@waiting) == [] end),
               "a later press there did not remove it: the × was not under the pointer"

        {:ok, context}
      end
    end
  end
end
