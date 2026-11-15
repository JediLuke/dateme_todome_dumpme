defmodule TodoMe.DoubleClickCaretAtBottomSpex do
  @moduledoc """
  A double-click on an open parent's caret, with the list scrolled to its
  end, shuts that parent and nothing else.

  From QA B-325 (shift 20261017-060001, P2-03 pass 2, mouse only): the first
  press shut the parent, its subtasks went, the scroll clamped to the new
  end and every row moved down, so another parent's caret came to lie under
  the pointer. The caret's repeat guard (B-225) matched the press by uuid
  only, so the second press shut that one too. B-323's family. Real presses
  60 ms apart; asserted against the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset
  alias TodoMe.TestHelpers.MemexSeeder

  # Title A-Z puts these two last, with the bulk rows above them.
  @upper "Water the plants"
  @lower "Write TodoMe spex"
  # Five rows between the carets: the upper parent and its four subtasks,
  # exactly what shutting the lower one (five subtasks) takes away.
  @upper_kids for n <- 1..4, do: "Upper kid #{n}"
  @lower_kids for n <- 1..5, do: "Lower kid #{n}"
  # The caret's slot, as spex 99 has it, and the last row's middle with the
  # list scrolled to its end in the 1680×1005 window.
  @caret_x 41
  @last_row_y 943
  @row_pitch 60

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A double-clicked caret at the list's end is one click",
    description: "the caret that slides under the pointer keeps its parent open",
    tags: [:list, :subtasks, :mouse, :scroll] do
    scenario "the lower parent shuts, the upper stays open" do
      given_ "two open parents at the end of a list scrolled to its end", context do
        seed_open_parents!()
        AppReset.scroll_list(-30)
        {:ok, context}
      end

      when_ "the lower parent's caret is double-clicked", context do
        y = lower_caret_y()
        Probes.click(@caret_x, y)
        Process.sleep(60)
        Probes.click(@caret_x, y)
        Process.sleep(700)
        {:ok, Map.put(context, :y, y)}
      end

      then_ "only the lower parent is shut", context do
        assert AppReset.wait_for_todos(&(row(&1, @lower).caret == :collapsed)),
               "the double-click missed the lower parent's caret"

        Process.sleep(300)

        assert row(AppReset.todos(), @upper).caret == :expanded,
               "the second press shut #{inspect(@upper)} as well"

        {:ok, context}
      end

      and_ "a deliberate click there later shuts the upper one", context do
        # Proves the upper caret really was under the pointer: the spex is
        # not passing because the second press hit nothing.
        Probes.click(@caret_x, context.y)

        assert AppReset.wait_for_todos(&(row(&1, @upper).caret == :collapsed)),
               "#{inspect(@upper)}'s caret was not under the pointer"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  # Setup, not the gesture under test: spex 29 drives the subtask field and
  # spex 99 and 131 the caret's press.
  defp seed_open_parents! do
    MemexSeeder.reset_with_bulk!(3)
    AppReset.reset_view!()
    TodoStore.set_sort(:title_asc)
    assert AppReset.wait_for_todos(&(&1.sort == :title_asc))

    for {parent, kids} <- [{@upper, @upper_kids}, {@lower, @lower_kids}] do
      uuid = AppReset.todo!(parent).uuid

      for kid <- kids do
        TodoStore.add_subtask(uuid, kid)
        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == kid end))
      end

      TodoStore.set_expanded(uuid, true)
      assert AppReset.wait_for_todos(&(row(&1, parent).caret == :expanded))
    end

    Process.sleep(300)
  end

  defp row(snap, title) do
    todo = Enum.find(snap.all, &(&1.title == title))
    Enum.find(snap.rows, &(&1.uuid == todo.uuid))
  end

  # Scrolled to its end, the last row sits at `@last_row_y`.
  defp lower_caret_y do
    rows = AppReset.todos().rows
    lower = AppReset.todo!(@lower).uuid
    index = Enum.find_index(rows, &(&1.uuid == lower))
    @last_row_y - (length(rows) - 1 - index) * @row_pitch
  end
end
