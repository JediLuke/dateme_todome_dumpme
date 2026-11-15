defmodule TodoMe.NarrowPaneBlockedBySpex do
  @moduledoc """
  The details pane's "+ blocked by…" field in a window narrower than
  1260 px: it is drawn right of Delete, or on its own row above the foot
  when Delete leaves no room, and a pressed candidate makes the open TODO
  wait on it.

  From QA B-282 (shift 20261016-132001): the root scene halves the window
  as a float, so the field's width came out as `180.0`, failed an
  `is_integer` guard, and the field was parked in every window from 1060
  to 1259 px wide. Typed with real key presses; the TODO is opened and the
  candidate picked by mouse.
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

  spex "Blocked by… in a narrower details pane",
    description: "the pane offers the field at 1100×800, and a picked row stores the link",
    tags: [:links, :details, :resize] do
    scenario "at 1100×800 the field is drawn and a pressed candidate becomes a blocker" do
      given_ "\"#{@waiting}\" is open in the pane of a 1100×800 window", context do
        ViewportResizer.resize(1100, 800)
        Process.sleep(900)
        AppReset.reset!()
        assert AppReset.wait_for_text?(@waiting)
        Process.sleep(300)
        AppReset.click_todo!(@waiting)
        uuid = AppReset.todo!(@waiting).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@waiting)} did not open it in the pane"

        assert AppReset.wait_for_on_screen?([:subtask_field])
        {:ok, Map.put(context, :uuid, uuid)}
      end

      then_ "blocked by… is on screen", context do
        assert AppReset.wait_for_on_screen?([:blocker_pick_field]),
               "the pane's blocked by… field is parked off screen at 1100×800"

        {:ok, context}
      end

      when_ "\"cobalt\" is typed in it and the listed TODO pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_field)

        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick)),
               "the press left focus at #{inspect(AppReset.view().focus)}"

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

    # QA B-317 (shift 20261017-040001): under 1060 px the foot has no room
    # right of Delete, and the field was parked: no route to add a link.
    scenario "at 1000×1000 the field has its own row and a pressed candidate becomes a blocker" do
      given_ "\"#{@waiting}\" is open in the pane of a 1000×1000 window", context do
        ViewportResizer.resize(1000, 1000)
        Process.sleep(900)
        AppReset.reset!()
        assert AppReset.wait_for_text?(@waiting)
        Process.sleep(300)
        AppReset.click_todo!(@waiting)
        uuid = AppReset.todo!(@waiting).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@waiting)} did not open it in the pane"

        assert AppReset.wait_for_on_screen?([:subtask_field])
        {:ok, Map.put(context, :uuid, uuid)}
      end

      then_ "blocked by… is on screen", context do
        assert AppReset.wait_for_on_screen?([:blocker_pick_field]),
               "the pane's blocked by… field is parked off screen at 1000×1000"

        {:ok, context}
      end

      when_ "\"cobalt\" is typed in it and the listed TODO pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_field)

        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick)),
               "the press left focus at #{inspect(AppReset.view().focus)}"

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
