defmodule TodoMe.ListScrollSpex do
  @moduledoc """
  The list scrolls under the wheel, on a list long enough for scrolling to be real.

  Pass 1's version seeded 40 rows and asserted
  `Query.text_visible?("scrollable row")` — true whether or not the wheel did
  anything. Every assertion here goes through `AppReset.row_owner_at/1`, which
  clicks a fixed screen point and reports which TODO Scenic's hit-testing put
  there. That is the only honest geometry oracle available: this app's text
  primitives all report `{0, 0}` through scenic_mcp, so nothing positional can
  be read off the script table.
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  # Comfortably more rows than any viewport shows at 56px each.
  @bulk 120

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)

    # Longer than the other spex wait, and deliberately: seeding publishes to
    # the stores, and a publish that lands while ToolsBar is still building its
    # dropdowns kills them mid-init ("Scene exited or crashed before it was
    # done initializing"). That is a real bug in its own right — see the boot
    # race noted in DEVIATIONS — but it is not what this file is testing.
    Process.sleep(3_000)
    MemexSeeder.reset_with_bulk!(@bulk)
    :ok
  end

  setup do
    ViewStore.close_details()
    TodoStore.set_filter(:all)
    TodoStore.set_sort(:title_asc)
    TodoStore.sync()
    ViewStore.sync()
    AppReset.scroll_list(400)
    :ok
  end

  spex "Scrolling a long list", description: "the wheel moves the rows", tags: [:list, :scroll] do
    scenario "the top row is the first row of the query" do
      given_ "a list far longer than the pane", context do
        visible = AppReset.todos().visible
        assert length(visible) > @bulk
        {:ok, Map.put(context, :order, Enum.map(visible, & &1.uuid))}
      end

      then_ "clicking the top row selects the query's first TODO", context do
        assert AppReset.row_owner_at(AppReset.row_point(0)) == hd(context.order)
        {:ok, context}
      end
    end

    scenario "the wheel moves the rows under the cursor" do
      given_ "the TODO currently at the top", context do
        order = AppReset.todos().visible |> Enum.map(& &1.uuid)
        top = AppReset.row_owner_at(AppReset.row_point(0))
        ViewStore.close_details()
        {:ok, context |> Map.put(:order, order) |> Map.put(:top, top)}
      end

      when_ "the wheel is turned down over the list", context do
        AppReset.scroll_list(-8)
        {:ok, context}
      end

      then_ "a different, later TODO is now at the top", context do
        moved = AppReset.row_owner_at(AppReset.row_point(0))

        refute moved == context.top,
               "the wheel changed nothing: the same TODO is still under the top row"

        assert index_of!(context.order, moved) > index_of!(context.order, context.top)
        {:ok, context}
      end
    end

    scenario "the ends of the list are reachable and hold" do
      given_ "the query's order", context do
        {:ok, Map.put(context, :order, AppReset.todos().visible |> Enum.map(& &1.uuid))}
      end

      when_ "the wheel is turned further down than the content", context do
        AppReset.scroll_list(-400)
        {:ok, context}
      end

      then_ "the last TODO in the query is the lowest row drawn", context do
        owner = AppReset.bottom_row_owner()
        ViewStore.close_details()

        assert owner == List.last(context.order),
               "scrolling to the bottom left #{inspect(position_of(context.order, owner))} " <>
                 "as the lowest row, not the last row " <>
                 "(#{length(context.order)} rows in the query)"

        {:ok, context}
      end

      when_ "the wheel is turned further up than the content", context do
        AppReset.scroll_list(400)
        {:ok, context}
      end

      then_ "the first TODO is back under the top row", context do
        assert AppReset.row_owner_at(AppReset.row_point(0)) == hd(context.order)
        {:ok, context}
      end
    end

    # The PRD's "turbo scroll (hold Shift)" was Met on paper only: the pane
    # had a turbo speed that nothing ever switched on (QA B-109).
    scenario "holding Shift turns the wheel into a fast scroll" do
      given_ "how far four notches go without Shift", context do
        order = AppReset.todos().visible |> Enum.map(& &1.uuid)
        AppReset.scroll_list(-4)
        plain = index_of!(order, AppReset.row_owner_at(AppReset.row_point(0)))
        AppReset.scroll_list(400)
        {:ok, context |> Map.put(:order, order) |> Map.put(:plain, plain)}
      end

      when_ "the same four notches are turned with Shift held", context do
        Keyboard.down(:key_leftshift)
        AppReset.scroll_list(-4)
        Keyboard.up(:key_leftshift, [:shift])
        {:ok, context}
      end

      then_ "the list went at least three times as far", context do
        turbo = index_of!(context.order, AppReset.row_owner_at(AppReset.row_point(0)))

        assert turbo >= 3 * max(context.plain, 1),
               "four notches with Shift held reached row #{turbo}; without Shift, " <>
                 "row #{context.plain}"

        {:ok, context}
      end

      when_ "Shift is up again and the list goes back to the top", context do
        AppReset.scroll_list(400)
        AppReset.scroll_list(-4)
        {:ok, context}
      end

      then_ "four notches go the ordinary distance", context do
        assert index_of!(context.order, AppReset.row_owner_at(AppReset.row_point(0))) ==
                 context.plain

        {:ok, context}
      end
    end
  end

  defp position_of(_order, nil), do: "no row"

  defp position_of(order, uuid) do
    case Enum.find_index(order, &(&1 == uuid)) do
      nil -> "a row not in the query"
      i -> "row #{i}"
    end
  end

  defp index_of!(order, uuid) do
    Enum.find_index(order, &(&1 == uuid)) ||
      flunk("a row was clicked that is not in the query at all: #{inspect(uuid)}")
  end
end
