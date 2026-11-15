defmodule TodoMe.BlockedByLineShortWindowSpex do
  @moduledoc """
  In a short window the details pane still shows a TODO's "Blocked by" line,
  and its × still removes the link.

  From QA B-347 (shift 20261017-142001, C-19 pass 2): at 1060×800 the
  description box has room for one text line, and the pane gave every line
  to the description, so after a "+ blocked by…" pick nothing in the pane
  said the TODO waited and the × that removes the link could not be pressed.
  """
  use SexySpex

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

  defp blocker_uuids(title) do
    case AppReset.todo!(title) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  defp open_waiting!(width, height) do
    ViewportResizer.resize(width, height)
    Process.sleep(900)
    AppReset.reset!()
    TodoStore.set_sort(:default)
    Process.sleep(600)
    waiting = AppReset.todo!(@waiting)
    AppReset.click_todo!(@waiting)

    assert AppReset.wait_for_view(&(&1.selected_uuid == waiting.uuid)),
           "the TODO did not open"

    waiting
  end

  defp press_cross_and_assert_gone!(blocker) do
    assert AppReset.wait_for_text_matching?(~r/^Blocked by$/),
           "the pane draws no \"Blocked by\" line"

    AppReset.click_element_at!(inspect({:blocker_remove, blocker.uuid}))

    assert AppReset.wait_for_todos(fn _todos -> blocker_uuids(@waiting) == [] end),
           "the × did not remove the link"
  end

  spex "A short window keeps the pane's Blocked by line and its ×",
    description: "the link a pick makes is shown, and the × removes it",
    tags: [:links, :details, :resize, :mouse] do
    scenario "1060×800: a mouse pick, then the ×" do
      given_ "Water the plants open, \"cobalt\" typed in its \"+ blocked by…\"", context do
        waiting = open_waiting!(1060, 800)
        assert AppReset.wait_for_on_screen?([:blocker_pick_field])
        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_field)
        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick))
        Process.sleep(200)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "cobalt was not listed"
        Process.sleep(300)
        {:ok, Map.put(context, :waiting, waiting)}
      end

      when_ "the candidate is pressed", context do
        AppReset.click_element_at!(:blocker_pick_0)
        blocker = AppReset.todo!(@blocker)

        assert AppReset.wait_for_todos(fn _todos ->
                 blocker_uuids(@waiting) == [blocker.uuid]
               end),
               "the pick made no link"

        Process.sleep(500)
        {:ok, Map.put(context, :blocker, blocker)}
      end

      then_ "the pane says Blocked by, and its × removes the link", context do
        press_cross_and_assert_gone!(context.blocker)
        {:ok, context}
      end
    end

    scenario "1060×760: a box with room for one line only" do
      given_ "a 760-tall window, Water the plants open and waiting on the cobalt TODO",
             context do
        waiting = open_waiting!(1060, 760)
        blocker = AppReset.todo!(@blocker)
        # Setup, not the gesture under test: the link is made by the store.
        TodoStore.add_blocker(waiting.uuid, blocker.uuid)

        assert AppReset.wait_for_todos(fn _todos -> blocker_uuids(@waiting) == [blocker.uuid] end)

        Process.sleep(500)
        {:ok, Map.put(context, :blocker, blocker)}
      end

      then_ "the pane still says Blocked by, and its × removes the link", context do
        press_cross_and_assert_gone!(context.blocker)
        {:ok, context}
      end
    end
  end
end
