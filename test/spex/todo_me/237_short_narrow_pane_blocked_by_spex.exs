defmodule TodoMe.ShortNarrowPaneBlockedBySpex do
  @moduledoc """
  In a window both narrower than 1060 px and too short for History, the
  details pane still offers "+ blocked by…", on its own row above the
  foot, and a pressed candidate makes the open TODO wait on it.

  From QA B-349 (shift 20261017-153001, C-20): B-317 gave the field that
  row only when History fits, so at 1000×650 it was parked, with about
  150 px of the pane empty and no other route to add a link. Typed with
  real key presses; the TODO is opened and the candidate picked by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @waiting "Fix the leaking tap"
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

  defp blocker_uuids(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  spex "Blocked by… in a short, narrow details pane",
    description: "at 1000×650 the field has a row, and a picked candidate stores the link",
    tags: [:links, :details, :resize, :mouse] do
    scenario "at 1000×650 a pressed candidate becomes a blocker" do
      given_ "\"#{@waiting}\" is open in the pane of a 1000×650 window", context do
        ViewportResizer.resize(1000, 650)
        Process.sleep(900)
        AppReset.reset!()
        assert AppReset.wait_for_text?(@waiting)
        Process.sleep(300)
        AppReset.click_todo!(@waiting)
        uuid = AppReset.todo!(@waiting).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@waiting)} did not open it in the pane"

        assert AppReset.wait_for_on_screen?([:delete_todo])
        {:ok, Map.put(context, :uuid, uuid)}
      end

      then_ "blocked by… is on screen", context do
        assert AppReset.wait_for_on_screen?([:blocker_pick_field]),
               "the pane's blocked by… field is parked off screen at 1000×650"

        {:ok, context}
      end

      when_ "\"cobalt\" is typed in it and the listed TODO pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_field)

        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick)),
               "the press left focus at #{inspect(AppReset.view().focus)}"

        Process.sleep(200)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "no TODO was listed"
        assert AppReset.wait_for_text?(@blocker)
        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_0)
        {:ok, context}
      end

      then_ "the open TODO now waits on it", context do
        blocker = AppReset.todo!(@blocker)

        assert AppReset.wait_for_todos(&(blocker_uuids(&1, context.uuid) == [blocker.uuid])),
               "links now: #{inspect(blocker_uuids(AppReset.todos(), context.uuid))}"

        {:ok, context}
      end
    end
  end
end
