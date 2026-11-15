defmodule TodoMe.RepeatRefusalOutranksSuccessLineSpex do
  @moduledoc """
  A write the busy memex refuses says so, even when the refusal before it
  said the same words.

  From QA B-437 (shift 20261019-014001, P2-01 pass 3 under the lock): a
  gesture that names its own success on the status bar ("No longer blocked
  by …", "Deleted …", "Now blocked by …", "Moved … under …") says it at
  once, while the store waits out the memex's 2-s busy timeout. The first
  refusal then replaced that line with "! Database busy". A second refusal
  in the same words was not news to the store: it kept the first one's
  time, so the gesture's success line, newer, stayed up its full 4 s over a
  write that never happened.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @waiting "Write TodoMe spex"
  @blocker "Fix the leaking tap"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp blocker_uuids(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  defp drawn_line?(regex), do: Enum.any?(ScenicMcp.Query.rendered_text_list(), &(&1 =~ regex))

  # Polls until `regex` is drawn, giving up at `deadline` (monotonic ms).
  defp drawn_by?(regex, deadline) do
    cond do
      drawn_line?(regex) -> true
      System.monotonic_time(:millisecond) >= deadline -> false
      true -> Process.sleep(50) && drawn_by?(regex, deadline)
    end
  end

  spex "A repeated refusal",
    description: "replaces the gesture's success line as the first one did",
    tags: [:links, :details, :status_bar, :memex, :persistence] do
    scenario "the × of a blocker is pressed twice while another program holds the memex" do
      given_ "\"#{@waiting}\" blocked by \"#{@blocker}\", open in the pane", context do
        AppReset.reset!()
        TodoStore.set_filter(:all)
        assert AppReset.wait_for_todos(&(&1.filter == :all and is_nil(&1.last_error)))
        waiting = AppReset.todo!(@waiting)
        blocker = AppReset.todo!(@blocker)

        # Setup, not the gesture under test.
        TodoStore.add_blocker(waiting.uuid, blocker.uuid)

        assert AppReset.wait_for_todos(&(blocker_uuids(&1, waiting.uuid) == [blocker.uuid])),
               "the link was never stored"

        Process.sleep(300)
        AppReset.click_todo!(@waiting)

        assert AppReset.wait_for_view(&(&1.selected_uuid == waiting.uuid)),
               "clicking the row did not open it"

        assert AppReset.wait_for_text_matching?(~r/^Blocked by$/), "no \"Blocked by\" line"
        Process.sleep(300)
        {:ok, Map.merge(context, %{waiting: waiting, blocker: blocker})}
      end

      when_ "the memex is held and the × is pressed: the first refusal", context do
        release = MemexSeeder.hold_write_lock_as_another_client!()
        context = Map.put(context, :release, release)
        AppReset.click_element_at!(inspect({:blocker_remove, context.blocker.uuid}))

        if not AppReset.wait_for_todos(&is_binary(&1.last_error), 6_000) do
          release.()
          flunk("the first refused write was never reported")
        end

        if not AppReset.wait_for_text_matching?(~r/^! Database busy$/, 6_000) do
          release.()
          flunk("the first refusal was never drawn")
        end

        {:ok, context}
      end

      then_ "a second press is refused too, and the line says so within the busy wait",
            context do
        pressed_at = System.monotonic_time(:millisecond)
        AppReset.click_element_at!(inspect({:blocker_remove, context.blocker.uuid}))
        success = ~r/^No longer blocked by/

        if not AppReset.wait_for_text_matching?(success, 2_000) do
          context.release.()
          flunk("the second press drew no \"No longer blocked by\" line")
        end

        # The memex refuses after its 2-s busy timeout; the success line
        # clears on its own 4 s after it went up, and the old refusal then
        # shows again. Only a refusal that is news beats that, so the
        # deadline runs from the press, not from first sight of the line: a
        # line seen late put it past the 4 s, and the spex passed (QA B-447).
        refused_in_time? = drawn_by?(~r/^! Database busy$/, pressed_at + 3_600)

        still_success? = drawn_line?(success)
        last_error = TodoStore.sync().last_error
        context.release.()

        if not refused_in_time? do
          flunk(
            "3.6 s after the second press, the status bar still read " <>
              "#{if still_success?, do: "\"No longer blocked by …\"", else: "something else"}; " <>
              "last_error #{inspect(last_error)}"
          )
        end

        assert blocker_uuids(TodoStore.sync(), context.waiting.uuid) == [context.blocker.uuid],
               "a refused × removed the link"

        {:ok, context}
      end

      then_ "once the lock goes, the same press removes the link and clears the error",
            context do
        AppReset.click_element_at!(inspect({:blocker_remove, context.blocker.uuid}))

        assert AppReset.wait_for_todos(fn todos ->
                 is_nil(todos.last_error) and blocker_uuids(todos, context.waiting.uuid) == []
               end),
               "after the lock: last_error #{inspect(TodoStore.sync().last_error)}"

        {:ok, context}
      end
    end
  end
end
