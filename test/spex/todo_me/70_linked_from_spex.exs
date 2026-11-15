defmodule TodoMe.LinkedFromSpex do
  @moduledoc """
  A TODO's details pane names the TODOs whose descriptions link to it, on a
  "Linked from" line at the foot of the description box, and a press on a
  name opens that TODO, even one the filter hides.

  From QA B-075 piece 4 (INBOX U-007 item 6): before it, a link could be
  followed forwards only; nothing on the target said it was linked.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @target "Fix the leaking tap"
  @shown "Write TodoMe spex"
  @hidden "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Linked from",
    description: "a TODO lists what links to it, and a press opens the source",
    tags: [:links, :details] do
    scenario "two TODOs link a third, one of them hidden by the filter" do
      given_ "a P2 TODO linked from a P3 one and an unprioritised one, under High priority",
             context do
        AppReset.reset!()
        target = AppReset.todo!(@target)
        shown = AppReset.todo!(@shown)
        hidden = AppReset.todo!(@hidden)

        # Setup, not the gesture under test: typing a link is the editor's
        # (spex 07) and, later, the `[[` picker's.
        for source <- [shown, hidden] do
          TodoStore.update_todo(source.uuid, %{
            description: "see [the tap](memex://#{target.uuid})"
          })
        end

        assert AppReset.wait_for_todos(fn todos ->
                 case Enum.find(todos.all, &(&1.uuid == target.uuid)) do
                   %{backlinks: backlinks} when is_list(backlinks) ->
                     from = for %{kind: "mentions", uuid: uuid} <- backlinks, do: uuid
                     shown.uuid in from and hidden.uuid in from

                   _none ->
                     false
                 end
               end),
               "the target never gained both backlinks"

        TodoStore.set_filter(:high_priority)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.filter == :high_priority and
                   Enum.any?(todos.visible, &(&1.uuid == target.uuid)) and
                   not Enum.any?(todos.visible, &(&1.uuid == hidden.uuid))
               end),
               "the filter should show the target and hide #{@hidden}"

        {:ok, Map.merge(context, %{target: target, shown: shown, hidden: hidden})}
      end

      when_ "the target is opened", context do
        assert AppReset.wait_for_text?(@target)
        Process.sleep(300)
        AppReset.click_todo!(@target)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.target.uuid)),
               "clicking the target's row did not open it"

        {:ok, context}
      end

      then_ "the pane says it is linked from both, and the hidden one by name", context do
        assert AppReset.wait_for_text?("Linked from"), "no \"Linked from\" line"
        # The list hides it, so its title on screen is the pane's.
        assert AppReset.wait_for_text?(@hidden), "\"#{@hidden}\" is not named"

        {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})
        ids = Enum.map(elements, &(Map.get(&1, "raw_id") || Map.get(&1, :raw_id)))

        for source <- [context.shown, context.hidden] do
          assert inspect({:linked_from, source.uuid}) in ids,
                 "\"#{source.title}\" has no pressable area on the Linked from line"
        end

        {:ok, context}
      end

      when_ "the hidden source's name is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(inspect({:linked_from, context.hidden.uuid}))
        {:ok, context}
      end

      then_ "the hidden source is open, with the list cursor on it", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.hidden.uuid)),
               "pressing the name left #{inspect(AppReset.view().selected_uuid)} open"

        assert AppReset.wait_for_todos(&(&1.cursor == context.hidden.uuid)),
               "the list cursor did not follow to the source"

        {:ok, context}
      end

      and_ "a TODO that nothing links has no Linked from line", context do
        assert AppReset.wait_for_no_text_outside_history?("Linked from"),
               "#{@hidden} is linked from nothing, yet the line is drawn"

        {:ok, context}
      end
    end
  end
end
