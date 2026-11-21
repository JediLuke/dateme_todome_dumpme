defmodule TodoMe.BlockerFieldMiddleBandSpex do
  @moduledoc """
  In a 960-wide window from 640 to 720 high the details pane draws
  Subtasks without History, and "+ blocked by…" had no row there: it was
  parked, with no word said, and the pane had no mouse route to add a
  blocker (QA F-030, T-121). T-95 part 2 gave every view 56 px and moved
  960×640, one of the three sizes every check uses, into that band.

  At 960×640 and 960×700 the field is drawn, a press on it takes the
  keyboard, and a press on a candidate stores the link. The field takes
  the Subtasks section's first row, so where a subtask is drawn there it
  stays parked, and the note that names History names it too.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @open "Fix the leaking tap"
  @blocker "Pay the electricity bill"
  @child "Buy a tap washer"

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

  defp blocker_uuids(title), do: linked(title, "blocked_by")

  defp linked(title, wanted) do
    case AppReset.todo!(title) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == wanted, do: u

      _none ->
        []
    end
  end

  for height <- [640, 700] do
    @height height

    spex "+ blocked by… at 960×#{@height}",
      description: "the field is drawn in the pane's middle band and a pick by mouse links",
      tags: [:links, :details, :mouse, :resize] do
      scenario "#{@open} open in a 960×#{@height} window" do
        given_ "the pane open on #{@open}", context do
          ViewportResizer.resize(960, @height)
          Process.sleep(900)
          AppReset.reset!()
          todo = AppReset.todo!(@open)
          assert AppReset.wait_for_text?(@open)
          AppReset.click_todo!(@open)

          assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid)),
                 "the TODO did not open"

          assert AppReset.wait_for_on_screen?([:blocker_pick_field]),
                 "\"+ blocked by…\" is not drawn at 960×#{@height}"

          Process.sleep(300)
          {:ok, context}
        end

        when_ "the field is pressed, \"elec\" typed and the candidate pressed", context do
          AppReset.click_element_at!(:blocker_pick_field)

          assert AppReset.wait_for_view(&(&1.focus == :blocker_pick)),
                 "a press on \"+ blocked by…\" did not take the keyboard"

          Process.sleep(200)
          Keyboard.type("elec")
          assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "\"elec\" listed nothing"
          Process.sleep(300)
          AppReset.click_element_at!(:blocker_pick_0)
          {:ok, context}
        end

        then_ "#{@open} is blocked by #{@blocker}", context do
          blocker = AppReset.todo!(@blocker)

          assert AppReset.wait_for_todos(fn _todos -> blocker_uuids(@open) == [blocker.uuid] end),
                 "no blocked-by link was stored"

          {:ok, context}
        end
      end
    end
  end

  spex "+ blocked by… gives way to a subtask at 960×640",
    description: "with a subtask on the section's first row the field parks and the note says so",
    tags: [:links, :details, :resize] do
    scenario "#{@open} with one subtask, in a 960×640 window" do
      given_ "#{@open} has a subtask", context do
        ViewportResizer.resize(960, 640)
        Process.sleep(900)
        AppReset.reset!()
        # Setup, not the gesture under test.
        TodoStore.create_todo(%{title: @child})

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @child))
               end)

        TodoStore.set_parent(AppReset.todo!(@child).uuid, AppReset.todo!(@open).uuid)

        open_uuid = AppReset.todo!(@open).uuid

        assert AppReset.wait_for_todos(fn _todos ->
                 linked(@child, "subtask_of") == [open_uuid]
               end)

        {:ok, context}
      end

      when_ "#{@open} is opened by a press on its row", context do
        todo = AppReset.todo!(@open)
        assert AppReset.wait_for_text?(@open)
        AppReset.click_todo!(@open)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid)), "the TODO did not open"
        {:ok, context}
      end

      then_ "the subtask has its row and the note names the parked field", context do
        assert AppReset.wait_for_text?(@child)
        assert AppReset.wait_for_text?("history and blocker field hidden: window too short")
        refute AppReset.wait_for_on_screen?([:blocker_pick_field], 600)
        {:ok, context}
      end
    end
  end
end
