defmodule TodoMe.DuePickerGivesTitleBackSpex do
  @moduledoc """
  After New TODO's Due calendar closes, the keyboard is back in the field it
  came from (T-136, QA F-039).

  The press on Due blurs Title and the open calendar takes the keyboard. The
  calendar told the dialog nothing when it closed by Esc or by a press
  outside it, and the dialog did nothing with a picked day but store it, so
  no field took the keyboard again: every letter typed after it was dropped
  until a field was pressed, and Tab walked on from Title. The contrib
  `DatePicker` now sends `{:date_picker_closed, id}` on every close, and the
  dialog gives the blurred field its keyboard back, as after any other press
  in the panel (QA B-125).

  Each scenario types a title, opens Due by mouse, closes it one way, types a
  letter and presses Create: the stored title holds the letter.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  # The calendar drops 2 px below the button; its day grid starts 55 px into
  # it, 10 px in, in 30 px cells 2 px apart (`date_picker.ex`). The third row
  # holds the month's 15th to 21st whichever weekday the 1st falls on.
  @grid_top 2 + 55
  @cell 32

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  spex "New TODO's Due calendar gives Title its keyboard back",
    description: "after a day, Esc or a press outside, typing goes on in Title",
    tags: [:dates, :new_todo, :keyboard] do
    scenario "closed by day at 1680×1005" do
      given_ "New TODO with a title typed and its Due calendar open", context do
        {:ok, Map.put(context, :title, open_calendar!(1680, 1005, "Pickday1680"))}
      end

      when_ "the calendar is closed by day and a letter is typed", context do
        close_and_type(:day)
        {:ok, context}
      end

      then_ "the letter is in Title, and Create stores the title and the due date", context do
        assert_stored!(context.title <> "Q", :day)
        {:ok, context}
      end
    end

    scenario "closed by esc at 1680×1005" do
      given_ "New TODO with a title typed and its Due calendar open", context do
        {:ok, Map.put(context, :title, open_calendar!(1680, 1005, "Pickesc1680"))}
      end

      when_ "the calendar is closed by esc and a letter is typed", context do
        close_and_type(:esc)
        {:ok, context}
      end

      then_ "the letter is in Title, and Create stores the title and the due date", context do
        assert_stored!(context.title <> "Q", :esc)
        {:ok, context}
      end
    end

    scenario "closed by outside at 1680×1005" do
      given_ "New TODO with a title typed and its Due calendar open", context do
        {:ok, Map.put(context, :title, open_calendar!(1680, 1005, "Pickoutside1680"))}
      end

      when_ "the calendar is closed by outside and a letter is typed", context do
        close_and_type(:outside)
        {:ok, context}
      end

      then_ "the letter is in Title, and Create stores the title and the due date", context do
        assert_stored!(context.title <> "Q", :outside)
        {:ok, context}
      end
    end

    scenario "closed by day at 960×640" do
      given_ "New TODO with a title typed and its Due calendar open", context do
        {:ok, Map.put(context, :title, open_calendar!(960, 640, "Pickday960"))}
      end

      when_ "the calendar is closed by day and a letter is typed", context do
        close_and_type(:day)
        {:ok, context}
      end

      then_ "the letter is in Title, and Create stores the title and the due date", context do
        assert_stored!(context.title <> "Q", :day)
        {:ok, context}
      end
    end

    scenario "closed by esc at 960×640" do
      given_ "New TODO with a title typed and its Due calendar open", context do
        {:ok, Map.put(context, :title, open_calendar!(960, 640, "Pickesc960"))}
      end

      when_ "the calendar is closed by esc and a letter is typed", context do
        close_and_type(:esc)
        {:ok, context}
      end

      then_ "the letter is in Title, and Create stores the title and the due date", context do
        assert_stored!(context.title <> "Q", :esc)
        {:ok, context}
      end
    end

    scenario "Tab walks on from Title after the calendar closes" do
      given_ "New TODO with a title typed and its Due calendar open", context do
        open_calendar!(1680, 1005, "Tabwalk")
        {:ok, context}
      end

      when_ "a day is pressed, then Tab, then a letter", context do
        close_calendar(:day)
        assert_calendar_closed!()
        Keyboard.chord(:key_tab)
        Process.sleep(200)
        Keyboard.type("D")
        {:ok, context}
      end

      then_ "the letter is in Description, and Title is as typed", context do
        AppReset.press_element!(:create_todo)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Tabwalk"))
               end),
               "Create did not store \"Tabwalk\" (Tab from Title should leave it alone)"

        todo = AppReset.todo!("Tabwalk")

        assert description_of(todo) == "D",
               "Tab after the calendar did not walk from Title to Description: " <>
                 "description #{inspect(description_of(todo))}"

        {:ok, context}
      end
    end
  end

  defp close_and_type(route) do
    close_calendar(route)
    assert_calendar_closed!()
    Keyboard.type("Q")
  end

  defp assert_stored!(title, route) do
    assert AppReset.wait_for_text?(title),
           "the letter typed after the calendar closed (#{inspect(route)}) is not in " <>
             "Title: #{inspect(title)} is not drawn"

    AppReset.press_element!(:create_todo)

    assert AppReset.wait_for_todos(fn todos -> Enum.any?(todos.all, &(&1.title == title)) end),
           "Create did not store #{inspect(title)}"

    due = due_date_of(AppReset.todo!(title))

    if route == :day,
      do: assert(due != nil, "the picked day was not stored with the TODO"),
      else: assert(due == nil, "closing without a day stored #{inspect(due)}")
  end

  defp open_calendar!(width, height, title) do
    MemexSeeder.reset!()
    AppReset.reset_view!()
    ViewportResizer.resize(width, height)
    Process.sleep(600)
    Keyboard.type("n")
    assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
    Process.sleep(500)
    Keyboard.type(title)
    assert AppReset.wait_for_text?(title), "the title was not typed into New TODO"
    AppReset.press_element!(:date_picker_button)

    assert AppReset.wait_for_text_count?("Su", 1),
           "the Due calendar did not open (its weekday header is not drawn)"

    title
  end

  defp close_calendar(:day) do
    {left, top, _w, height} = AppReset.element_rect!(:date_picker_button)
    Probes.click(left + 10 + 3 * @cell + 15, top + height + @grid_top + 2 * @cell + 15)
  end

  defp close_calendar(:esc), do: Keyboard.chord(:key_esc)

  # The button is outside the calendar: a press there only closes it.
  defp close_calendar(:outside) do
    {x, y} = AppReset.element_point!(:date_picker_button)
    Probes.click(x, y)
  end

  # The calendar draws its weekday header only while open.
  defp assert_calendar_closed! do
    assert AppReset.wait_for_text_count?("Su", 0), "the Due calendar did not close"
    Process.sleep(200)
  end

  # A TODO's description is its tidbit's `data` (`lib/memex/todos.ex`).
  defp description_of(%{data: data}) when is_binary(data), do: data
  defp description_of(_todo), do: ""

  # A `%Date{}` right after the write, an ISO string after a reload (spex 23).
  defp due_date_of(%{meta: [meta | _rest]}) when is_map(meta) do
    case Map.get(meta, "due_date") do
      %Date{} = date ->
        date

      iso when is_binary(iso) ->
        with {:ok, date} <- Date.from_iso8601(iso), do: date, else: (_ -> nil)

      _ ->
        nil
    end
  end

  defp due_date_of(_todo), do: nil
end
