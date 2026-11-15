defmodule TodoMe.WaitingBadgeSpex do
  @moduledoc """
  A TODO waiting on open blockers says so on its list row and its board card:
  "waiting on N", counting the blockers still open. A done TODO with an open
  blocker draws none (it is finished), and ticking the blocker done in the
  list takes the badge away.

  From QA B-275 piece 4b (INBOX U-011: "⛓ waiting on 2"; the UI font has no
  ⛓, so the words carry it). Before it a link was invisible on the row.
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.AppReset

  @waiting "Water the plants"
  @blocker "Fix the leaking tap"
  @second_blocker "Pay the electricity bill"
  @done_waiting "Shipped it"
  @done_blocker "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Waiting badge",
    description: "a waiting TODO's row and card say how many open blockers it waits on",
    tags: [:links, :list, :kanban] do
    scenario "two blockers, a finished waiter, then one blocker ticked done" do
      given_ "\"#{@waiting}\" waits on two open TODOs, and the done \"#{@done_waiting}\" on one",
             context do
        AppReset.reset!()
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)
        second = AppReset.todo!(@second_blocker)
        done_waiting = AppReset.todo!(@done_waiting)
        done_blocker = AppReset.todo!(@done_blocker)

        assert done_waiting.status == "done" and
                 Enum.all?(
                   [blocker, second, done_blocker],
                   &(&1.status not in ["done", "cancelled"])
                 ),
               "the fixture's statuses changed"

        # Setup, not the gesture under test: the picker has its own spex (182).
        TodoStore.add_blocker(waiting.uuid, blocker.uuid)
        TodoStore.add_blocker(waiting.uuid, second.uuid)
        TodoStore.add_blocker(done_waiting.uuid, done_blocker.uuid)

        assert AppReset.wait_for_todos(fn todos ->
                 length(blocked_by(todos, waiting.uuid)) == 2 and
                   blocked_by(todos, done_waiting.uuid) == [done_blocker.uuid]
               end),
               "the links were never stored"

        {:ok, Map.merge(context, %{waiting: waiting, blocker: blocker})}
      end

      then_ "the list row says \"waiting on 2\", and only once", context do
        assert AppReset.wait_for_text_matching?(~r/^waiting on 2$/),
               "no \"waiting on 2\" drawn; drawn: #{inspect(waiting_labels())}"

        assert waiting_labels() == ["waiting on 2"],
               "the done TODO drew a badge too: #{inspect(waiting_labels())}"

        {:ok, context}
      end

      when_ "the blocker's checkbox is ticked in the list", context do
        AppReset.click_checkbox!(@blocker)
        {:ok, context}
      end

      then_ "the blocker is done and the row says \"waiting on 1\"", context do
        assert AppReset.wait_for_todos(&(status_in(&1, context.blocker.uuid) == "done")),
               "the tick never completed \"#{@blocker}\""

        assert AppReset.wait_for_text_matching?(~r/^waiting on 1$/),
               "the badge did not count down; drawn: #{inspect(waiting_labels())}"

        assert waiting_labels() == ["waiting on 1"]
        {:ok, context}
      end

      when_ "the board opens", context do
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban)), "the board never opened"
        {:ok, context}
      end

      then_ "the waiting card in Blocked says \"waiting on 1\"", context do
        # The list's rows go when the board replaces them: wait for the board's
        # Blocked header, so the badge counted below is the card's.
        assert AppReset.wait_for_text_matching?(~r/^Blocked  \d+$/),
               "the board's Blocked column was never drawn"

        assert AppReset.wait_for_text_matching?(~r/^waiting on 1$/),
               "no badge on the board's card; drawn: #{inspect(waiting_labels())}"

        assert waiting_labels() == ["waiting on 1"],
               "the board drew #{inspect(waiting_labels())}"

        {:ok, context}
      end
    end
  end

  defp waiting_labels do
    Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^waiting on \d+$/))
  end

  defp blocked_by(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  defp status_in(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      nil -> :missing
      todo -> todo.status
    end
  end
end
