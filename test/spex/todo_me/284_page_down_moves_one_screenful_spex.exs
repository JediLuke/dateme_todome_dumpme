defmodule TodoMe.PageDownMovesOneScreenfulSpex do
  @moduledoc """
  Page Down moves the cursor one screenful, as the help says, so paging
  down a list draws every row on the way.

  From B-395 (shift 20261018-083001): Page Down always moved ten rows. In an
  800×500 window the list draws six, so from the first row the first press
  showed rows 6-11 and the second rows 16-21: rows 12-15 were never drawn.
  What is drawn is read with a press: after a Page Down the cursor's row is
  drawn at the list's foot (the chase spex 283 relies on), so after the
  second one the row at the list's top must be no lower than the row just
  below the first page's cursor. The semantic table can't say: a row's
  bounds there ignore the list's scroll.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  @prefix "Page284 row"
  @rows 40

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  # A failure stops before `restore!/1`, which would leave the window at
  # 800×500 and the rows behind for every later file (QA B-416).
  setup do
    on_exit(fn ->
      MemexSeeder.delete_prefixed_as_another_client!(@prefix)
      ViewportResizer.resize(1680, 1005)
    end)

    :ok
  end

  spex "Page Down moves one screenful and skips no row",
    description:
      "Page Down twice from the first row in an 800x500 window draws every row up to the cursor",
    tags: [:list, :keyboard, :layout] do
    scenario "two Page Downs in a short window" do
      given_ "49 TODOs under Default in an 800x500 window, the first row open", context do
        original = ViewportResizer.viewport_size()
        AppReset.reset!()
        AppReset.reset_view!()
        MemexSeeder.write_many_as_another_client!(@rows, @prefix)
        TodoStore.set_sort(:default)
        TodoStore.set_cursor(nil)

        assert AppReset.wait_for_todos(
                 fn snap -> snap.filter == :all and length(snap.visible) == 9 + @rows end,
                 10_000
               ),
               "the store never listed all #{9 + @rows} TODOs"

        ViewportResizer.resize(800, 500)
        Process.sleep(900)
        visible = TodoStore.sync().visible
        first = hd(visible)
        Probes.send_mouse_click(400, 140)

        assert wait_until(fn -> ViewStore.sync().selected_uuid == first.uuid end),
               "a press on the first row didn't open it"

        Process.sleep(500)
        {:ok, Map.merge(context, %{original: original, visible: visible})}
      end

      when_ "Page Down is pressed twice, then the list's top row is pressed", context do
        first_page = page_down!(context.visible, 0)
        second_page = page_down!(context.visible, first_page)
        Process.sleep(500)
        # The details pane has the window's right half: the list is x 0-400.
        Probes.send_mouse_click(200, 140)
        Process.sleep(200)

        assert wait_until(fn ->
                 ViewStore.sync().selected_uuid != Enum.at(context.visible, second_page).uuid
               end),
               "a press on the list's top row didn't open it"

        selected = ViewStore.sync().selected_uuid
        top = Enum.find_index(context.visible, &(&1.uuid == selected))

        {:ok, Map.merge(context, %{first_page: first_page, second_page: second_page, top: top})}
      end

      then_ "each press moved a screenful, and no row went by undrawn", context do
        restore!(context.original)

        assert context.first_page >= 4,
               "the first Page Down moved #{context.first_page} rows: less than a screenful"

        assert context.top <= context.first_page + 1,
               "the first Page Down ended on row #{context.first_page + 1} (at the list's " <>
                 "foot) and the second on row #{context.second_page + 1}, with row " <>
                 "#{context.top + 1} at the top: rows " <>
                 "#{context.first_page + 2}-#{context.top} were never drawn"

        {:ok, context}
      end
    end
  end

  defp page_down!(visible, from) do
    Keyboard.chord(:key_pagedown)

    assert wait_until(fn -> cursor_index(visible) not in [nil, from] end),
           "Page Down didn't move the cursor from row #{from + 1}"

    Process.sleep(300)
    cursor_index(visible)
  end

  defp restore!(original) do
    MemexSeeder.delete_prefixed_as_another_client!(@prefix)

    case original do
      {width, height} -> ViewportResizer.resize(width, height)
      _unknown -> ViewportResizer.resize(1680, 1005)
    end

    Process.sleep(900)
  end

  defp cursor_index(visible) do
    cursor = TodoStore.sync().cursor
    Enum.find_index(visible, &(&1.uuid == cursor))
  end

  defp wait_until(fun) do
    Enum.find_value(1..300, fn _try -> fun.() or (Process.sleep(10) && nil) end)
  end
end
