defmodule TodoMe.MovedTodoLeftAtListFootSpex do
  @moduledoc """
  A write that re-sorts the open TODO to the list's last, barely shown row
  leaves the list where it was (T-160).

  From QA B-345 (shift 20261017-133001, pass 2 on the pane's pickers in a
  short window): at 1000×800, "↳ make subtask of…" moved Water the plants
  under Garden bed three, and its row landed at index 11, its top 4 px
  above the list's foot. The list follows a re-sort that takes the open
  TODO out of view (QA B-175), but counted those 4 px as "in view", so
  only the highlight's top edge showed.

  T-160 (Luke, 2026-11-23, INBOX U-155) took the chase away: a re-sorted
  row moves at once and the list stays put, so the triage goes on from the
  place the TODO left. This is the case that once scrolled by the least
  (one part-shown row), so it is where a leftover chase would still show.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @moved "Water the plants"
  @parent "Garden bed three"
  @gardens ["Garden bed one", "Garden bed two", "Garden bed three", "Garden bed four"]

  # At 1000×744 the list pane runs from y 52 to 716 (the status bar is
  # under it); rows are 60 px apart, each card 56 px tall. B-345 was found at
  # 1000×800 under a 56 px title bar (rows from 108, foot 772); without the
  # title bar 56 px less height gives the same 664 px list and the same row
  # 11 whose top is 4 px above the foot (T-95 part 2).
  @height 744
  @list_top 52
  @list_foot 716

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

  defp screen_point!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  spex "The open TODO a re-sort puts at the list's foot is not scrolled after",
    description: "make subtask of… moves the open TODO to a part-shown row; the list stays put",
    tags: [:subtasks, :details, :list, :scroll, :mouse, :resize] do
    scenario "a 1000×744 window, Water the plants moved under Garden bed three" do
      given_ "four Garden TODOs and \"bed three\" typed in Water the plants' make subtask of…",
             context do
        ViewportResizer.resize(1000, @height)
        Process.sleep(900)
        AppReset.reset!()

        # Setup, not the gesture under test: the rows that push the new
        # parent down the list, after the fixture under Default.
        TodoStore.set_sort(:default)
        for title <- @gardens, do: TodoStore.create_todo(%{title: title})

        assert AppReset.wait_for_todos(fn _todos ->
                 titles = Enum.map(AppReset.todos().all, & &1.title)
                 Enum.all?(@gardens, &(&1 in titles))
               end)

        moved = AppReset.todo!(@moved)
        parent = AppReset.todo!(@parent)
        # The new rows re-sort the list; let it settle before aiming at a row.
        Process.sleep(1_000)
        assert AppReset.wait_for_text?(@moved)
        AppReset.click_todo!(@moved)

        assert AppReset.wait_for_view(&(&1.selected_uuid == moved.uuid)),
               "the TODO did not open"

        assert AppReset.wait_for_on_screen?([:parent_pick_field])
        Process.sleep(300)
        AppReset.click_element_at!(:parent_pick_field)
        assert AppReset.wait_for_view(&(&1.focus == :parent_pick))
        Process.sleep(200)
        Keyboard.type("bed three")
        assert AppReset.wait_for_on_screen?([:parent_pick_0]), "\"bed three\" listed nothing"
        Process.sleep(300)

        # Where the list's first row is drawn before the write.
        todos = AppReset.todos()
        top = Enum.find_value(todos.all, &(&1.uuid == hd(todos.rows).uuid && &1.title))

        {:ok,
         Map.merge(context, %{
           point: screen_point!(:parent_pick_0),
           moved: moved,
           parent: parent,
           top_y: AppReset.row_y!(top)
         })}
      end

      when_ "the candidate is pressed", context do
        {x, y} = context.point
        Probes.click(x, y)
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the TODO is moved to the part-shown row and the list has not scrolled", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.rows, &(&1.uuid == context.moved.uuid and &1.depth == 1))
               end),
               "Water the plants was not moved under Garden bed three"

        todos = AppReset.todos()
        index = Enum.find_index(todos.rows, &(&1.uuid == context.moved.uuid))
        assert todos.cursor == context.moved.uuid
        # The case the bug needs: the row whose top is just inside the foot.
        assert @list_top + index * 60 > @list_foot - 60 and @list_top + index * 60 < @list_foot,
               "row #{index} is not the part-shown row at the list's foot"

        # The list's first row (the moved TODO may have been it) is drawn
        # where the first row was: the scroll offset is the same.
        top = Enum.find_value(todos.all, &(&1.uuid == hd(todos.rows).uuid && &1.title))
        top_y = AppReset.row_y!(top)

        assert top_y == context.top_y,
               "the list's first row is drawn at y #{top_y}, not #{context.top_y}: " <>
                 "the list scrolled after the re-sorted TODO"

        # The geometry oracle: a real press says what is drawn there. The
        # last whole row slot is still the row that was there, not the TODO.
        lower = AppReset.row_owner_at({220, @list_foot - 10})

        assert lower != context.moved.uuid,
               "the list's last whole row is the moved TODO: the list followed it"

        {:ok, context}
      end
    end
  end
end
