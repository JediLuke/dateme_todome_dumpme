defmodule TodoMe.SpaceHintOnDoneRowSpex do
  @moduledoc """
  Space toggles: it completes an open TODO and reopens a done one
  ("Complete / reopen" in Help). The status bar's hint says which.

  From QA B-432 (shift 20261019-001001; P2-02's B-425 leftover): with the
  highlight on "Shipped it", which is done, the hints read "space done",
  and space reopened it.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @done "Shipped it"
  @open "Write TodoMe spex"
  @reopen ~r/^j\/k move\s+enter open\s+space reopen\s+n new\s+\/ search$/
  @complete ~r/^j\/k move\s+enter open\s+space done\s+n new\s+\/ search$/

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp status(title), do: Enum.find(TodoStore.sync().all, &(&1.title == title)).status

  defp hints_drawn,
    do: Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/j\/k move/))

  spex "The space hint over a done row",
    description: "says reopen over a done TODO and done over an open one",
    tags: [:list, :details, :keyboard, :hints, :complete] do
    scenario "a done row, then an open one" do
      given_ "\"#{@done}\" open from a press on its row", context do
        AppReset.reset!()
        TodoStore.set_filter(:all)
        assert AppReset.wait_for_todos(&(&1.filter == :all))
        assert status(@done) == "done"
        uuid = AppReset.todo!(@done).uuid
        AppReset.click_todo!(@done)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid and &1.focus == :list))
        {:ok, Map.put(context, :uuid, uuid)}
      end

      then_ "the hints say space reopens it", context do
        if not AppReset.wait_for_text_matching?(@reopen),
          do: flunk("hints drawn over a done row: #{inspect(hints_drawn())}")

        {:ok, context}
      end

      when_ "space is pressed", context do
        Keyboard.type(" ")

        assert AppReset.wait_for_todos(fn snap ->
                 Enum.any?(snap.all, &(&1.uuid == context.uuid and &1.status != "done"))
               end),
               "space did not reopen #{inspect(@done)}"

        {:ok, context}
      end

      then_ "the hints say space completes it again", context do
        if not AppReset.wait_for_text_matching?(@complete),
          do: flunk("hints drawn over the reopened row: #{inspect(hints_drawn())}")

        {:ok, context}
      end

      then_ "an open row says done too", context do
        uuid = AppReset.todo!(@open).uuid
        AppReset.click_todo!(@open)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        assert status(@open) != "done"

        if not AppReset.wait_for_text_matching?(@complete),
          do: flunk("hints drawn over an open row: #{inspect(hints_drawn())}")

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
