defmodule TodoMe.BlockerFieldMiddleBandSpex do
  @moduledoc """
  In a 960-wide window from 640 to 720 high the details pane draws
  Subtasks without History, and "+ blocked by…" had no row there: it was
  parked, with no word said, and the pane had no mouse route to add a
  blocker (QA F-030, T-121). T-95 part 2 gave every view 56 px and moved
  960×640, one of the three sizes every check uses, into that band.

  At 960×640 and 960×700 the field is drawn, a press on it takes the
  keyboard, and a press on a candidate stores the link. The field takes
  the Subtasks section's first row, and under one to three subtasks the
  row after the last one, its box under it below one subtask and above it
  below two or three (T-121's design answer: it parked under one subtask
  over 88 px of empty pane). Four fill the section: it parks, and the note
  that names History names it too.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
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

  defp dates(title) do
    case AppReset.todo!(title).meta do
      [meta | _rest] when is_map(meta) -> Map.take(meta, ["due_date", "planned_date"])
      _none -> %{}
    end
  end

  # A subtask added by a press on "+ add a subtask…", typing and Enter.
  defp add_subtask!(title) do
    AppReset.focus_field!(:subtask_field)
    Keyboard.type(title)
    Keyboard.chord(:key_enter)
    open_uuid = AppReset.todo!(@open).uuid

    assert AppReset.wait_for_todos(fn todos ->
             Enum.any?(todos.all, &(&1.title == title)) and
               linked(title, "subtask_of") == [open_uuid]
           end),
           "\"#{title}\" was not added as a subtask"

    Process.sleep(300)
  end

  defp open_in_960!(height) do
    ViewportResizer.resize(960, height)
    Process.sleep(900)
    AppReset.reset!()
    todo = AppReset.todo!(@open)
    assert AppReset.wait_for_text?(@open)
    AppReset.click_todo!(@open)
    assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid)), "the TODO did not open"
    Process.sleep(300)
  end

  # "+ blocked by…" sits 26 px a subtask under "↳ make subtask of…", which
  # stays beside the first subtask row, plus 4 px clear of the last row.
  defp field_gap do
    {_px, py} = AppReset.element_origin!(:parent_pick_field)
    {_bx, by} = AppReset.element_origin!(:blocker_pick_field)
    by - py
  end

  for {height, count} <- [{640, 1}, {720, 1}, {640, 2}, {640, 3}] do
    @height height
    @count count

    spex "+ blocked by… under #{@count} subtask(s) at 960×#{@height}",
      description: "the field takes the first free row under the subtasks and a pick links",
      tags: [:links, :details, :mouse, :resize] do
      scenario "#{@open} with #{@count} subtask(s) added by mouse, 960×#{@height}" do
        given_ "#{@open} open, with #{@count} subtask(s) added through its field", context do
          open_in_960!(@height)
          due = dates(@open)
          for i <- 1..@count, do: add_subtask!("Tap step #{i}")

          assert AppReset.wait_for_on_screen?([:blocker_pick_field]),
                 "\"+ blocked by…\" is not drawn under #{@count} subtask(s)"

          assert field_gap() == 26 * @count + 4,
                 "\"+ blocked by…\" is not on the row after the last subtask"

          {:ok, Map.put(context, :due, due)}
        end

        when_ "the field is pressed, \"elec\" typed and the candidate pressed", context do
          AppReset.click_element_at!(:blocker_pick_field)

          assert AppReset.wait_for_view(&(&1.focus == :blocker_pick)),
                 "a press on \"+ blocked by…\" did not take the keyboard"

          Process.sleep(200)
          Keyboard.type("elec")
          assert AppReset.wait_for_on_screen?([:blocker_pick_0]), "\"elec\" listed nothing"
          Process.sleep(300)
          {_x, field_y} = AppReset.element_origin!(:blocker_pick_field)
          {_x, pick_y} = AppReset.element_origin!(:blocker_pick_0)

          # Two rows fit under one subtask; under two or three it opens above.
          if @count == 1,
            do: assert(pick_y > field_y, "the box did not open under the field"),
            else: assert(pick_y < field_y, "the box did not open above the field")

          AppReset.click_element_at!(:blocker_pick_0)
          {:ok, context}
        end

        then_ "#{@open} is blocked by #{@blocker}, its dates untouched", context do
          blocker = AppReset.todo!(@blocker)

          assert AppReset.wait_for_todos(fn _todos -> blocker_uuids(@open) == [blocker.uuid] end),
                 "no blocked-by link was stored"

          assert dates(@open) == context.due, "a pick on the box changed a date"
          {:ok, context}
        end
      end
    end
  end

  spex "+ blocked by… parks under four subtasks at 960×640 and comes back under two",
    description: "four subtasks fill the section: the field parks and the note names it",
    tags: [:links, :details, :resize] do
    scenario "#{@open} with four subtasks, then two, in a 960×640 window" do
      given_ "#{@open} open, with four subtasks added through its field", context do
        open_in_960!(640)
        for i <- 1..4, do: add_subtask!("Tap step #{i}")
        {:ok, context}
      end

      then_ "the field parks and the note names it, clear of the Description label", context do
        assert AppReset.wait_for_text?("Tap step 4")
        assert AppReset.wait_for_text?("history, + blocked by… hidden: window too short")
        refute AppReset.wait_for_on_screen?([:blocker_pick_field], 600)
        {:ok, context}
      end

      when_ "two of the subtasks leave it", context do
        # Setup, not the gesture under test: what is tested is the pane
        # following the count.
        for i <- [3, 4], do: TodoStore.set_parent(AppReset.todo!("Tap step #{i}").uuid, nil)

        assert AppReset.wait_for_todos(fn _todos -> linked("Tap step 4", "subtask_of") == [] end)
        {:ok, context}
      end

      then_ "the field is back, on the row after the second subtask", context do
        assert AppReset.wait_for_on_screen?([:blocker_pick_field]),
               "\"+ blocked by…\" did not come back under two subtasks"

        assert field_gap() == 26 * 2 + 4
        {:ok, context}
      end
    end
  end
end
