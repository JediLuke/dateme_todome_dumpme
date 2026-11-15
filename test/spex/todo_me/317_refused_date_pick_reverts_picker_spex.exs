defmodule TodoMe.RefusedDatePickRevertsPickerSpex do
  @moduledoc """
  A date pick the busy memex refuses does not stay on the picker's button.

  From QA B-438 (shift 20261019-021001, P2-01 pass 3's last leftovers under
  the lock): the contrib DatePicker shows a picked day on its button at
  once, and the pane writes it. When the memex refused the write ("!
  Database busy"), the pane's graph still held the stored date it had
  always held, so Scenic sent the picker nothing, and its button kept
  saying the refused day: a due date that was never stored.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder, ViewportResizer}

  @title "Plan the cobalt expedition"

  # Window points at 1680×1005 (spex 85, B-150): the pane's Due button, and
  # from it the calendar's first week row and Sunday column. Week rows and
  # day columns are 32 px apart.
  @due_button {945, 336}
  @first_sunday_offset {-60, 89}
  @cell 32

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

  spex "A refused date pick",
    description: "leaves the Due button on what is stored, not on the refused day",
    tags: [:dates, :details, :memex, :persistence] do
    scenario "a day is picked while another program holds the memex" do
      given_ "an undated TODO open in the pane", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(600)
        TodoStore.set_filter(:all)
        assert AppReset.wait_for_todos(&(&1.filter == :all and is_nil(&1.last_error)))

        todo = AppReset.todo!(@title)
        assert due_date_of(todo) == nil
        AppReset.click_todo!(@title)
        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid)), "the row did not open"
        assert AppReset.wait_for_text_matching?(~r/^Due date$/), "no empty Due button"
        Process.sleep(400)

        # The parked New TODO dialog draws its own "Due date" placeholder, so
        # only the count tells the pane's button apart (QA B-447).
        placeholders = Enum.count(ScenicMcp.Query.rendered_text_list(), &(&1 == "Due date"))

        today = AppReset.todos().today
        shown = Calendar.strftime(today, "%b %d, %Y")

        {:ok,
         Map.merge(context, %{
           todo: todo,
           today: today,
           shown: ~r/^#{shown}$/,
           placeholders: placeholders
         })}
      end

      when_ "the memex is held and today is picked from the Due calendar", context do
        release = MemexSeeder.hold_write_lock_as_another_client!()
        pick_day(context.today)

        # The pick reached the pane's button: its placeholder gave way.
        if not AppReset.wait_for_text_count?("Due date", context.placeholders - 1, 1_500) do
          release.()
          flunk("the picked day never showed on the pane's Due button")
        end

        if not AppReset.wait_for_todos(&is_binary(&1.last_error), 6_000) do
          release.()
          flunk("the refused pick was never reported")
        end

        {:ok, Map.put(context, :release, release)}
      end

      then_ "the button goes back to \"Due date\", and nothing is stored", context do
        # The pane hears the refusal at once; give the picker a moment.
        deadline = System.monotonic_time(:millisecond) + 1_500
        reverted? = gone_by?(context.shown, deadline)
        stored = due_date_of(AppReset.todo!(@title))
        context.release.()

        if not reverted?,
          do: flunk("after the refusal the Due button still reads the refused day")

        assert stored == nil, "a refused pick stored #{inspect(stored)}"

        assert AppReset.wait_for_text_count?("Due date", context.placeholders),
               "the pane's Due button did not go back to its \"Due date\" placeholder"

        {:ok, context}
      end

      then_ "once the lock goes, the same pick is stored and shown", context do
        Probes.send_mouse_move(300, 700)
        Process.sleep(400)
        pick_day(context.today)

        assert AppReset.wait_for_todos(fn todos ->
                 due_date_of(Enum.find(todos.all, &(&1.uuid == context.todo.uuid))) ==
                   context.today and is_nil(todos.last_error)
               end),
               "after the lock: due #{inspect(due_date_of(AppReset.todo!(@title)))}"

        assert AppReset.wait_for_text_matching?(context.shown), "the stored day is not shown"
        {:ok, context}
      end
    end
  end

  defp pick_day(day) do
    {bx, by} = @due_button
    Probes.click(bx, by)
    Process.sleep(500)

    before = rem(Date.day_of_week(Date.beginning_of_month(day)), 7)
    index = before + day.day - 1
    {dx, dy} = @first_sunday_offset
    Probes.click(bx + dx + rem(index, 7) * @cell, by + dy + div(index, 7) * @cell)
  end

  defp drawn?(regex), do: Enum.any?(ScenicMcp.Query.rendered_text_list(), &(&1 =~ regex))

  defp gone_by?(regex, deadline) do
    cond do
      not drawn?(regex) -> true
      System.monotonic_time(:millisecond) >= deadline -> false
      true -> Process.sleep(50) && gone_by?(regex, deadline)
    end
  end

  defp due_date_of(%{meta: [meta | _rest]}) when is_map(meta) do
    case Map.get(meta, "due_date") do
      %Date{} = date ->
        date

      iso when is_binary(iso) ->
        with({:ok, date} <- Date.from_iso8601(iso), do: date, else: (_ -> nil))

      _missing ->
        nil
    end
  end

  defp due_date_of(_todo), do: nil
end
