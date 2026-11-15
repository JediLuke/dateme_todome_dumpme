defmodule TodoMe.LoneFootNameWholeSpex do
  @moduledoc """
  A foot line ("Blocked by", "Blocks") naming one TODO gives it the rest
  of the line, not a third of it.

  From QA B-381 (shift 20261018-023001): in an 800-px window a blocker's
  pane read "Blocks Water the plan…" with two thirds of the line empty,
  and the waiting TODO's read "Blocked by Plan the cobalt…": every name
  was capped at a third of the line, a share meant for lines naming
  several TODOs. Opened by mouse; asserted on the drawn text runs, which
  hold each title twice once the pane names it (the row draws it too).
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, MemexSeeder, ViewportResizer}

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

  spex "One name on a foot line at 800 px",
    description: "the name is drawn whole when the line has room",
    tags: [:details, :blocked_by, :resize] do
    scenario "each end of one blocked-by link is opened by mouse" do
      given_ "\"Water the plants\" blocked by the cobalt TODO, an 800-px window", context do
        AppReset.reset!()
        ViewportResizer.resize(800, 1000)
        Process.sleep(800)
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)
        # Setup, not the gesture under test: the link.
        MemexSeeder.add_blocker_as_another_client!(@waiting, @blocker)
        {:ok, Map.merge(context, %{waiting: waiting, blocker: blocker})}
      end

      when_ "the blocker's row is clicked", context do
        AppReset.click_todo!(@blocker)
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.blocker.uuid))
        {:ok, context}
      end

      then_ "its Blocks line names \"Water the plants\" whole", context do
        assert AppReset.wait_for_text_count?(@waiting, 2),
               "the Blocks line does not draw \"#{@waiting}\" whole: " <>
                 inspect(Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ "Water")))

        {:ok, context}
      end

      when_ "the waiting TODO's row is clicked", context do
        AppReset.click_todo!(@waiting)
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.waiting.uuid))
        {:ok, context}
      end

      then_ "its Blocked by line names the cobalt TODO whole", context do
        assert AppReset.wait_for_text_count?(@blocker, 2),
               "the Blocked by line does not draw \"#{@blocker}\" whole: " <>
                 inspect(Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ "cobalt")))

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
