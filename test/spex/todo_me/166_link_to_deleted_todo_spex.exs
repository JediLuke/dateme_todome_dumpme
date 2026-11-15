defmodule TodoMe.LinkToDeletedTodoSpex do
  @moduledoc """
  A description link to a TODO deleted since is drawn as gone: its stored
  text, dimmed, with nothing to press.

  From QA B-261: the store holds live TODOs only, and the linking TODO's
  own `mentions` record still named the target, so the pane took it for
  some other memex tidbit, drew it as a live link and, pressed, said "That
  link is to a memex note, not a TODO".
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.AppReset

  @source "Write TodoMe spex"
  @target "Old idea"
  @live "Fix the leaking tap"
  @stored "the old plan"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A link to a deleted TODO",
    description: "a link whose target was deleted keeps its stored text and can't be pressed",
    tags: [:links, :details] do
    scenario "the target is deleted after the link was saved" do
      given_ "a TODO linking two others, one of them deleted since", context do
        AppReset.reset!()
        source = AppReset.todo!(@source)
        target = AppReset.todo!(@target)
        live = AppReset.todo!(@live)

        # Setup, not the gesture under test: the save gives the source its
        # `mentions` records (spex 107 types links through the picker), and
        # the delete is the pane's Delete (spex 09).
        TodoStore.update_todo(source.uuid, %{
          description:
            "after [#{@stored}](memex://#{target.uuid}) and [the tap](memex://#{live.uuid})"
        })

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == source.uuid and &1.data =~ target.uuid))
               end),
               "the description was never saved"

        TodoStore.delete_todo(target.uuid)

        assert AppReset.wait_for_todos(
                 &(not Enum.any?(&1.all, fn t -> t.uuid == target.uuid end))
               ),
               "the target was never deleted"

        {:ok, Map.merge(context, %{source: source, target: target, live: live})}
      end

      when_ "the source is opened by its row", context do
        assert AppReset.wait_for_text?(@source)
        Process.sleep(300)
        AppReset.click_todo!(@source)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.source.uuid)),
               "clicking the source's row did not open it"

        {:ok, context}
      end

      then_ "the deleted target's link shows its stored text, not the old title", context do
        assert AppReset.wait_for_text?(@stored),
               "a link to a deleted TODO should keep its stored text, \"#{@stored}\""

        refute ScenicMcp.Query.text_visible?(@target),
               "the link drew the deleted TODO's title, as if it were alive"

        {:ok, context}
      end

      and_ "it has no pressable area, while the live link beside it does", context do
        Process.sleep(300)
        {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})
        ids = Enum.map(elements, &(Map.get(&1, "raw_id") || Map.get(&1, :raw_id)))

        assert inspect({:description_link, context.live.uuid}) in ids,
               "the live link registered no pressable area"

        refute inspect({:description_link, context.target.uuid}) in ids,
               "the link to the deleted TODO can still be pressed (it says \"a memex note\")"

        {:ok, context}
      end
    end
  end
end
