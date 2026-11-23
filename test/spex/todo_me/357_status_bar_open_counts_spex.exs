defmodule TodoMe.StatusBarOpenCountsSpex do
  @moduledoc """
  The status bar's left end says how much is open in the whole collection:
  "n open", "n late" (only when there are any) and "n due today" (only when
  there are any), after the view's own "N of M TODOs" (T-98 part 1a; shell
  spec §2, DESIGN.md "Status bar"). Its right end is today in words, as
  "Saturday 21 November" (part 1b).

  The expected counts are worked out here from the store's snapshot, not
  from the app's code. The gesture is a real press on a late TODO's
  checkbox: the counts follow it, and follow it back when the TODO is
  reopened the same way.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @checkbox_x 16
  @late "Fix the leaking tap"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    on_exit(fn -> AppReset.reset!() end)
    :ok
  end

  spex "The status bar counts what is open, late and due today",
    description: "counts of the whole collection, following a tick and its undo",
    tags: [:status_bar, :list] do
    scenario "the fixture's counts, then a late TODO ticked done and reopened" do
      given_ "the fixture, in the list", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_todos(&Enum.any?(&1.visible, fn t -> t.title == @late end))
        expected = counts()
        assert expected.late > 0, "the fixture has no late TODO to tick"
        assert_counts_drawn!(expected)
        {:ok, Map.put(context, :before, expected)}
      end

      then_ "the right end is today in words", context do
        todos = AppReset.todos()
        in_words = Calendar.strftime(todos.today, "%A %-d %B")

        expected =
          if is_binary(todos.time_zone),
            do: in_words <> " · " <> String.replace(todos.time_zone, "_", " "),
            else: in_words

        assert AppReset.wait_for_text_matching?(~r/^#{Regex.escape(expected)}$/),
               "the status bar does not end #{inspect(expected)}: #{inspect(drawn())}"

        {:ok, context}
      end

      when_ "the late TODO's checkbox is pressed", context do
        tick!(@late, &(&1 == "done"), "done")
        {:ok, context}
      end

      then_ "one fewer is open and one fewer is late", context do
        expected = counts()
        assert expected.open == context.before.open - 1
        assert expected.late == context.before.late - 1
        assert_counts_drawn!(expected)
        {:ok, context}
      end

      when_ "its checkbox is pressed again", context do
        tick!(@late, &(to_string(&1) not in ["done", "cancelled"]), "open again")
        {:ok, context}
      end

      then_ "the counts are back where they were", context do
        assert counts() == context.before
        assert_counts_drawn!(context.before)
        {:ok, context}
      end
    end
  end

  defp tick!(title, status?, meant) do
    Process.sleep(600)
    {x, y} = AppReset.row_point!(title, @checkbox_x)
    Probes.click(x, round(y))

    assert AppReset.wait_for_todos(fn todos ->
             Enum.any?(todos.all, &(&1.title == title and status?.(&1.status)))
           end),
           "the checkbox press on #{inspect(title)} did not make it #{meant}"
  end

  # What the bar should say, from the snapshot alone: open is anything not
  # done or cancelled; late is an open TODO due before today (or, with no
  # due date, planned before it); due today is an open TODO due today.
  defp counts do
    today = TodoStore.today()
    open = Enum.reject(AppReset.todos().all, &(to_string(&1.status) in ["done", "cancelled"]))

    %{
      open: length(open),
      late: Enum.count(open, &late?(&1, today)),
      due_today: Enum.count(open, &(day(&1, "due_date") == today))
    }
  end

  defp late?(todo, today) do
    case day(todo, "due_date") || day(todo, "planned_date") do
      %Date{} = date -> Date.compare(date, today) == :lt
      nil -> false
    end
  end

  defp day(%{meta: meta}, key) do
    meta
    |> List.wrap()
    |> Enum.find_value(fn
      %{^key => value} -> value
      _other -> nil
    end)
    |> case do
      %Date{} = date -> date
      %DateTime{} = datetime -> DateTime.to_date(datetime)
      value when is_binary(value) -> value |> String.slice(0, 10) |> Date.from_iso8601() |> ok()
      _other -> nil
    end
  end

  defp ok({:ok, date}), do: date
  defp ok(_error), do: nil

  defp assert_counts_drawn!(%{open: open, late: late, due_today: due_today}) do
    assert AppReset.wait_for_text_matching?(~r/^#{open} open$/),
           "the status bar does not say \"#{open} open\": #{inspect(drawn())}"

    assert_item!(~r/^\d+ late$/, late, "#{late} late")
    assert_item!(~r/^\d+ due today$/, due_today, "#{due_today} due today")
  end

  defp assert_item!(pattern, 0, _text) do
    assert AppReset.wait_for_todos(fn _ -> not Enum.any?(drawn(), &(&1 =~ pattern)) end),
           "a zero count is drawn: #{inspect(Enum.filter(drawn(), &(&1 =~ pattern)))}"
  end

  defp assert_item!(_pattern, _count, text) do
    assert AppReset.wait_for_text_matching?(~r/^#{text}$/),
           "the status bar does not say #{inspect(text)}: #{inspect(drawn())}"
  end

  defp drawn, do: ScenicMcp.Query.rendered_text_list()
end
