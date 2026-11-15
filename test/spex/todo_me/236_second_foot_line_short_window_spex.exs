defmodule TodoMe.SecondFootLineShortWindowSpex do
  @moduledoc """
  In a short window, where the details pane's description box has room for
  one foot line, a TODO that is both blocked and blocking still says it
  blocks something.

  From QA B-348 (shift 20261017-145001, the B-347 follow-up): at 1060×740
  the box drew "Blocked by" and dropped the "Blocks" line without a word,
  so the blocker's own pane said nothing about the TODO waiting on it.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @waiting "Water the plants"
  @middle "Plan the cobalt expedition"
  @first "Old idea"
  @tap "Fix the leaking tap"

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

  defp blocker_uuids(title) do
    case AppReset.todo!(title) do
      %{links: links} when is_list(links) ->
        for %{kind: kind, uuid: u} <- links, to_string(kind) == "blocked_by", do: u

      _none ->
        []
    end
  end

  spex "A one-line description box still says the TODO blocks another",
    description: "the dropped foot line is named, not lost",
    tags: [:links, :details, :resize, :mouse] do
    scenario "1060×740: the cobalt TODO waits on one TODO and blocks another" do
      given_ "Water waits on cobalt, and cobalt waits on Old idea", context do
        ViewportResizer.resize(1060, 740)
        Process.sleep(900)
        AppReset.reset!()
        TodoStore.set_filter(:all)
        TodoStore.set_sort(:default)
        Process.sleep(600)
        waiting = AppReset.todo!(@waiting)
        middle = AppReset.todo!(@middle)
        first = AppReset.todo!(@first)
        # Setup, not the gesture under test: the links are made by the store.
        TodoStore.add_blocker(waiting.uuid, middle.uuid)
        TodoStore.add_blocker(middle.uuid, first.uuid)

        assert AppReset.wait_for_todos(fn _todos ->
                 blocker_uuids(@waiting) == [middle.uuid] and
                   blocker_uuids(@middle) == [first.uuid]
               end),
               "the store did not make both links"

        Process.sleep(500)
        {:ok, Map.put(context, :middle, middle)}
      end

      when_ "the cobalt TODO's row is pressed", context do
        AppReset.click_todo!(@middle)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.middle.uuid)),
               "the cobalt TODO did not open"

        Process.sleep(500)
        {:ok, context}
      end

      then_ "the pane says Blocked by, and also that it blocks something", context do
        assert AppReset.wait_for_text_matching?(~r/^Blocked by$/),
               "the pane draws no \"Blocked by\" line"

        assert AppReset.wait_for_text_matching?(~r/\bBlocks\b/),
               "the pane says nothing about the TODO this one blocks: " <>
                 inspect(ScenicMcp.Query.rendered_text_list())

        # The renderer drops a text run's leading spaces, so a trailer drawn
        # as "  + Linked from: 3" sat flush against "+ 1 more" (QA B-350).
        refute Enum.any?(
                 ScenicMcp.Query.rendered_text_list(),
                 &String.match?(&1, ~r/^\s+\+ (Blocks|Linked from|\d+ more lines?)\b/)
               ),
               "the foot's trailer leans on leading spaces the renderer drops: " <>
                 inspect(ScenicMcp.Query.rendered_text_list())

        {:ok, context}
      end
    end

    scenario "800×560: blocked, blocking and linked from, in the narrowest pane" do
      given_ "the tap waits on Water, Old idea waits on the tap, and a description links the tap",
             context do
        ViewportResizer.resize(800, 560)
        Process.sleep(900)
        AppReset.reset!()
        TodoStore.set_filter(:all)
        TodoStore.set_sort(:default)
        Process.sleep(600)
        # The tap waits on the top row, so the Default order keeps it second
        # and on screen in a 560-tall window.
        subject = AppReset.todo!(@tap)
        top = AppReset.todo!(@waiting)
        first = AppReset.todo!(@first)
        linker = AppReset.todo!("Write TodoMe spex")
        # Setup, not the gesture under test: links and description by the store.
        TodoStore.add_blocker(subject.uuid, top.uuid)
        TodoStore.add_blocker(first.uuid, subject.uuid)

        TodoStore.update_todo(linker.uuid, %{
          description: "see [#{@tap}](memex://#{subject.uuid})"
        })

        assert AppReset.wait_for_todos(fn _todos ->
                 blocker_uuids(@tap) == [top.uuid] and
                   blocker_uuids(@first) == [subject.uuid] and
                   AppReset.todo!("Write TodoMe spex").data =~ subject.uuid
               end),
               "the store did not make the links"

        Process.sleep(500)
        {:ok, Map.put(context, :subject, subject)}
      end

      when_ "the tap's row is pressed", context do
        AppReset.click_todo!(@tap)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.subject.uuid)),
               "the tap did not open"

        Process.sleep(500)
        {:ok, context}
      end

      then_ "the pane says Blocked by, and names the lines it has no room for", context do
        assert AppReset.wait_for_text_matching?(~r/^Blocked by$/),
               "the pane draws no \"Blocked by\" line"

        assert AppReset.wait_for_text_matching?(~r/^\s*\+ (Blocks|\d+ more lines?)\b/),
               "the pane does not say it left foot lines out: " <>
                 inspect(ScenicMcp.Query.rendered_text_list())

        {:ok, context}
      end
    end
  end
end
