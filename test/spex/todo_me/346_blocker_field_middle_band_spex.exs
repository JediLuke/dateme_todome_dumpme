defmodule TodoMe.BlockerFieldMiddleBandSpex do
  @moduledoc """
  In a 960-wide window from 640 to 720 high the details pane draws
  Subtasks without History, and "+ blocked by…" had no row there: it was
  parked, with no word said, and the pane had no mouse route to add a
  blocker (QA F-030, T-121). T-95 part 2 gave every view 56 px and moved
  960×640, one of the three sizes every check uses, into that band.

  At 960×640 and 960×700 the field is drawn, a press on it takes the
  keyboard, and a press on a candidate stores the link.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @open "Fix the leaking tap"
  @blocker "Pay the electricity bill"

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
end
