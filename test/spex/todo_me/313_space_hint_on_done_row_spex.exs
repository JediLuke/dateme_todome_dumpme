defmodule TodoMe.SpaceHintOnDoneRowSpex do
  @moduledoc """
  Space toggles: it completes an open TODO and reopens a done one
  ("Complete / reopen" in Help). The status bar's hint said which until
  T-98 took the hints out; what space does is now held from the store.

  From QA B-432 (shift 20261019-001001; P2-02's B-425 leftover): with the
  highlight on "Shipped it", which is done, the hints read "space done",
  and space reopened it.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @done "Shipped it"
  @open "Write TodoMe spex"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp status(title), do: Enum.find(TodoStore.sync().all, &(&1.title == title)).status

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

      then_ "the status bar offers no keys over it", context do
        assert AppReset.key_hints() == [], "key hints drawn: #{inspect(AppReset.key_hints())}"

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

      then_ "space again completes it again", context do
        Keyboard.type(" ")

        assert AppReset.wait_for_todos(fn snap ->
                 Enum.any?(snap.all, &(&1.uuid == context.uuid and &1.status == "done"))
               end),
               "the second space did not complete #{inspect(@done)}"

        {:ok, context}
      end

      then_ "space on an open row completes it", context do
        uuid = AppReset.todo!(@open).uuid
        AppReset.click_todo!(@open)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        assert status(@open) != "done"

        Keyboard.type(" ")

        assert AppReset.wait_for_todos(fn snap ->
                 Enum.any?(snap.all, &(&1.uuid == uuid and &1.status == "done"))
               end),
               "space did not complete #{inspect(@open)}"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
