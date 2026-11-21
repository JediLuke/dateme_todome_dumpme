defmodule TodoMe.ParkedPickGivesKeyboardBackSpex do
  @moduledoc """
  When a shrink parks "make subtask of…" or "+ blocked by…" while it holds
  the keyboard, its Enter still takes the candidate the pane names (QA
  B-213, B-318), and then hands the keyboard back to the list: nothing on
  screen holds it any more.

  From QA B-351 (shift 20261017-153001, C-20): after that Enter the parked
  field kept the keyboard, and the next `j` was typed into a field nobody
  could see. Typed with real key presses; fields pressed by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @subject "Plan the cobalt expedition"
  @parent "Water the plants"
  @waiting "Fix the leaking tap"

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

  defp linked(title, kind) do
    case AppReset.todo!(title) do
      %{links: links} when is_list(links) ->
        for %{kind: k, uuid: u} <- links, to_string(k) == kind, do: u

      _none ->
        []
    end
  end

  defp open!(title, {width, height}) do
    ViewportResizer.resize(width, height)
    Process.sleep(900)
    AppReset.reset!()
    assert AppReset.wait_for_text?(title)
    Process.sleep(300)
    AppReset.click_todo!(title)
    uuid = AppReset.todo!(title).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "pressing #{inspect(title)} did not open it in the pane"

    uuid
  end

  # The store saying `focus: :list` is only its intent: B-351's field kept
  # the keyboard itself, so prove a real key reaches the list (QA B-412).
  # Step towards a row that exists: up unless the TODO is the top row.
  defp assert_next_key_moves_cursor!(uuid) do
    top? = Enum.find_index(AppReset.todos().visible, &(&1.uuid == uuid)) in [0, nil]
    Process.sleep(200)
    Keyboard.type(if top?, do: "j", else: "k")

    assert AppReset.wait_for_todos(&(&1.cursor not in [nil, uuid])),
           "a key after the Enter did not move the cursor: a parked field nobody " <>
             "can see still has the keyboard"
  end

  spex "A parked pick field gives the keyboard back after its Enter",
    description: "Enter on a field a shrink parked picks, then the list has the keyboard",
    tags: [:links, :subtasks, :details, :resize, :keyboard] do
    # 1300×640 parked it until T-95 part 2 gave the pane 56 px: it is then
    # drawn, and the shrink goes to 590; for the same reason
    # 1000×590 draws "+ blocked by…" now, and its shrink goes to 500.
    scenario "make subtask of…, parked at 1300×590" do
      given_ "\"wat\" is typed in make subtask of… at 1300×740", context do
        uuid = open!(@subject, {1300, 740})
        assert AppReset.wait_for_on_screen?([:parent_pick_field])
        Process.sleep(300)
        AppReset.click_element_at!(:parent_pick_field)

        assert AppReset.wait_for_view(&(&1.focus == :parent_pick)),
               "the press left focus at #{inspect(AppReset.view().focus)}"

        Process.sleep(200)
        Keyboard.type("wat")
        assert AppReset.wait_for_text_matching?(~r/Water the plants/)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the window shrinks to 1300×590 and Enter is pressed", context do
        ViewportResizer.resize(1300, 590)
        Process.sleep(900)

        assert AppReset.wait_for_text_matching?(~r/Enter moves under: Water the plants/),
               "the parked field's note is missing"

        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the TODO is under Water, and the list has the keyboard", context do
        parent = AppReset.todo!(@parent)

        assert AppReset.wait_for_todos(fn _ ->
                 linked(@subject, "subtask_of") == [parent.uuid]
               end),
               "parent links now: #{inspect(linked(@subject, "subtask_of"))}"

        assert AppReset.wait_for_view(&(&1.focus == :list)),
               "the keyboard stayed with a parked field: focus #{inspect(AppReset.view().focus)}"

        assert_next_key_moves_cursor!(context.uuid)
        {:ok, context}
      end
    end

    scenario "+ blocked by…, parked at 1000×500" do
      given_ "\"cobalt\" is typed in blocked by… at 1000×650", context do
        uuid = open!(@waiting, {1000, 650})
        assert AppReset.wait_for_on_screen?([:blocker_pick_field])
        Process.sleep(300)
        AppReset.click_element_at!(:blocker_pick_field)

        assert AppReset.wait_for_view(&(&1.focus == :blocker_pick)),
               "the press left focus at #{inspect(AppReset.view().focus)}"

        Process.sleep(200)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "no TODO was listed"
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the window shrinks to 1000×500 and Enter is pressed", context do
        ViewportResizer.resize(1000, 500)
        Process.sleep(900)

        assert AppReset.wait_for_text_matching?(~r/Enter adds blocked by: /),
               "the parked field's note is missing"

        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the tap waits on cobalt, and the list has the keyboard", context do
        blocker = AppReset.todo!(@subject)

        assert AppReset.wait_for_todos(fn _ ->
                 linked(@waiting, "blocked_by") == [blocker.uuid]
               end),
               "blocked-by links now: #{inspect(linked(@waiting, "blocked_by"))}"

        assert AppReset.wait_for_view(&(&1.focus == :list)),
               "the keyboard stayed with a parked field: focus #{inspect(AppReset.view().focus)}"

        assert_next_key_moves_cursor!(context.uuid)
        {:ok, context}
      end
    end
  end
end
