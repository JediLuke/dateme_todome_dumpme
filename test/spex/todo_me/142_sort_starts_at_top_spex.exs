defmodule TodoMe.SortStartsAtTopSpex do
  @moduledoc """
  QA B-180 / Q-039 (shift 20261015-202001): with 69 rows, Filter → Active put
  the highlight on row 1, and Sort → Title Z-A then opened the list on its
  last screen, chasing that row to the bottom.

  The user's answer: a sort change starts at the top of the list. With the
  details pane closed, the highlight moves to the new first row; with the
  pane open, the list follows the open TODO, so the pane and the highlight
  still agree. Filter and search changes keep today's behaviour.
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @bulk 60
  # Indices in the toolbar's menus (`tools_bar.ex`). A Filter pick writes its
  # query into the search bar: Active is "is:open".
  @active 2
  @title_desc 7

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    # As spex 02: a publish during the tools bar's boot kills its dropdowns.
    Process.sleep(3_000)
    MemexSeeder.reset_with_bulk!(@bulk)
    :ok
  end

  spex "A sort change starts at the top",
    description: "pane closed: the highlight goes to the new first row; open: it stays",
    tags: [:list, :scroll, :sort, :mouse] do
    scenario "with the pane closed, Title Z-A after Active shows its top, highlighted" do
      given_ "Active picked from the Filter box, which highlights row 1", context do
        AppReset.reset_view!()
        AppReset.choose_option!(:filter_select, @active)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "is:open" and is_binary(todos.cursor)
               end),
               "the Filter box did not pick Active"

        todos = AppReset.todos()
        assert todos.cursor == hd(todos.visible).uuid
        {:ok, Map.put(context, :was, todos.cursor)}
      end

      when_ "Title Z-A is picked from the Sort box", context do
        # The last pick holds the pointer for 500 ms (B-154).
        Process.sleep(600)
        AppReset.choose_option!(:sort_select, @title_desc)

        assert AppReset.wait_for_todos(fn todos -> todos.sort == :title_desc end),
               "the Sort box did not pick Title Z-A"

        {:ok, context}
      end

      then_ "the highlight is on the new first row, and that row is at the top", context do
        todos = AppReset.todos()
        first = hd(todos.visible)

        assert todos.cursor == first.uuid,
               "the highlight stayed on #{inspect(title_of(todos, todos.cursor))}, " <>
                 "not the new first row #{inspect(first.title)}"

        assert AppReset.row_owner_at(AppReset.row_point(0)) == first.uuid,
               "the list does not start at its top: row 1 on screen is not " <>
                 inspect(first.title)

        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        {:ok, context}
      end
    end

    scenario "with the pane open, Title Z-A follows the open TODO to the end" do
      given_ "Title A-Z, and its first row opened by a click", context do
        AppReset.reset_view!()
        TodoStore.set_sort(:title_asc)
        assert AppReset.wait_for_todos(fn todos -> todos.sort == :title_asc end)

        # The last scenario's pick holds the pointer for 500 ms (B-154).
        Process.sleep(600)
        first = hd(AppReset.todos().visible)
        AppReset.click_todo!(first.title)

        assert AppReset.wait_for_view(&(&1.selected_uuid == first.uuid)),
               "clicking #{inspect(first.title)} did not open its pane"

        {:ok, Map.put(context, :uuid, first.uuid)}
      end

      when_ "Title Z-A is picked from the Sort box", context do
        Process.sleep(500)
        AppReset.choose_option!(:sort_select, @title_desc)

        assert AppReset.wait_for_todos(fn todos -> todos.sort == :title_desc end),
               "the Sort box did not pick Title Z-A"

        {:ok, context}
      end

      then_ "the pane and the highlight keep the TODO, and its row is in view", context do
        todos = AppReset.todos()

        assert todos.cursor == context.uuid,
               "the highlight left the open TODO for " <>
                 inspect(title_of(todos, todos.cursor))

        assert ViewStore.sync().selected_uuid == context.uuid
        assert List.last(todos.visible).uuid == context.uuid

        assert AppReset.bottom_row_owner() == context.uuid,
               "the open TODO's row is not in view: the list did not follow it"

        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        {:ok, context}
      end
    end
  end

  defp title_of(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      nil -> nil
      todo -> todo.title
    end
  end
end
