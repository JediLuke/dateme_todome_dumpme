defmodule TodoMe.BoardSortStartsColumnsAtTopSpex do
  @moduledoc """
  A new sort starts every board column at its top; the cursor's column then
  scrolls to its card.

  From QA B-304 (shift 20261017-004001): with 309 TODOs on the board and the
  cursor on "Water the plants" (In progress), Untriaged wheeled down ≈160
  cards kept that scroll through a pick of "Title A-Z", so the column opened
  on "Bulk row 163", in the middle of the new order, with nothing to say it
  was scrolled. Q-039: "A sort change starts at the top of the list"; Q-038:
  the board keeps the card its highlight is on. Here at 800×400, where the
  fixture's Untriaged overflows, driven by the wheel and the Sort box; the
  check is a press on the column's first card slot, which must open the
  column's first TODO in the new order.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  # Index in the toolbar's Sort box (`tools_bar.ex`).
  @title_asc 6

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

  defp untriaged(todos) do
    {_key, _title, items} = Enum.find(todos.board, fn {key, _t, _i} -> key == :untriaged end)
    items
  end

  spex "A sort change starts the board's columns at their top", tags: [:kanban, :sort, :mouse] do
    scenario "Untriaged scrolled to its foot, the cursor in Blocked, then Title A-Z" do
      given_ "the board at 800×400 under Default, Untriaged scrolled to its foot", context do
        TodoStore.set_sort(:default)
        assert AppReset.wait_for_todos(&(&1.sort == :default))
        Keyboard.chord(:key_tab)
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        # The cursor in another column, so only the sort can move Untriaged.
        guide = AppReset.todo!("Read Widgex guide")
        TodoStore.set_cursor(guide.uuid)
        assert AppReset.wait_for_todos(&(&1.cursor == guide.uuid))
        ViewportResizer.resize(800, 400)
        Process.sleep(800)
        Probes.send_scroll(0, -10, 80, 250)
        Process.sleep(500)
        {:ok, context}
      end

      when_ "Title A-Z is picked from the Sort box", context do
        # The last pick holds the pointer for 500 ms (B-154).
        Process.sleep(600)
        AppReset.choose_option!(:sort_select, @title_asc)

        assert AppReset.wait_for_todos(&(&1.sort == :title_asc)),
               "the Sort box did not pick Title A-Z"

        Process.sleep(600)
        first = AppReset.todos() |> untriaged() |> hd()
        {:ok, Map.put(context, :first, first)}
      end

      then_ "a press on Untriaged's first card slot opens its first TODO", context do
        # The column's first card, under the band (no title bar since T-95 part 2).
        Probes.click(80, 119)

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.first.uuid end),
               "the first card slot opened #{inspect(AppReset.view().selected_uuid)}, not " <>
                 "#{inspect(context.first.title)}: the column kept its scroll through the sort"

        {:ok, context}
      end
    end
  end
end
