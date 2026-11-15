defmodule TodoMe.DescriptionLinksSpex do
  @moduledoc """
  A description's `[Title](memex://<uuid>)` links draw as links in the
  details pane, under the target's current title, and a press opens the
  target, even one the filter hides. A link whose target is gone shows its
  stored text and can't be pressed.

  From QA B-075 piece 2 (INBOX U-007): before it, the pane drew the raw
  markup, `[Old idea](memex://3dc10e1c-…)`, as plain text.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @source "Write TodoMe spex"
  @target "Old idea"
  @gone "00000000-0000-0000-0000-000000000000"
  @note "A plain memex note"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Links in a description",
    description: "a link names its target's current title, and a press opens it",
    tags: [:links, :details] do
    scenario "a link to a TODO the filter hides" do
      given_ "a P3 TODO whose description links an unprioritised one, under High priority",
             context do
        AppReset.reset!()
        source = AppReset.todo!(@source)
        target = AppReset.todo!(@target)

        # Setup, not the gesture under test: the stored text is a stale
        # title, so only the target's current one proves the pane looked it
        # up. Typing the link is piece 3's picker (and spex 07's editor).
        TodoStore.update_todo(source.uuid, %{
          description:
            "see [a stale name](memex://#{target.uuid}) first, " <>
              "not [Lost one](memex://#{@gone})"
        })

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == source.uuid and &1.data =~ target.uuid))
               end),
               "the description was never saved"

        TodoStore.set_filter(:high_priority)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.filter == :high_priority and
                   Enum.any?(todos.visible, &(&1.uuid == source.uuid)) and
                   not Enum.any?(todos.visible, &(&1.uuid == target.uuid))
               end),
               "the filter should show the source and hide the target"

        {:ok, Map.merge(context, %{source: source, target: target})}
      end

      when_ "the source is opened", context do
        assert AppReset.wait_for_text?(@source)
        Process.sleep(300)
        AppReset.click_todo!(@source)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.source.uuid)),
               "clicking the source's row did not open it"

        {:ok, context}
      end

      then_ "the link reads as the target's current title, not the markup", context do
        # The list hides the target, so its title on screen is the link's.
        assert AppReset.wait_for_text?(@target),
               "the link should draw as \"#{@target}\""

        refute ScenicMcp.Query.text_visible?("a stale name")
        refute ScenicMcp.Query.text_visible?("memex://")

        assert AppReset.wait_for_text?("Lost one"),
               "a link to a TODO that is gone should keep its stored text"

        {:ok, context}
      end

      and_ "a link to nothing has no pressable area", context do
        {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})
        ids = Enum.map(elements, &(Map.get(&1, "raw_id") || Map.get(&1, :raw_id)))

        assert inspect({:description_link, context.target.uuid}) in ids,
               "the live link registered no pressable area"

        refute inspect({:description_link, @gone}) in ids
        {:ok, context}
      end

      when_ "the link is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(inspect({:description_link, context.target.uuid}))
        {:ok, context}
      end

      then_ "the hidden target is open, with the list cursor on it", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.target.uuid)),
               "pressing the link left #{inspect(AppReset.view().selected_uuid)} open"

        assert AppReset.wait_for_todos(&(&1.cursor == context.target.uuid)),
               "the list cursor did not follow to the target"

        {:ok, context}
      end
    end

    scenario "a link to a memex note that isn't a TODO" do
      given_ "a TODO whose description links a plain memex note", context do
        AppReset.reset!()
        source = AppReset.todo!(@source)
        note = MemexSeeder.plant_note!(@note)

        # Setup, as above: the stored text is not the note's title.
        TodoStore.update_todo(source.uuid, %{description: "read [the note](memex://#{note})"})

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == source.uuid and &1.data =~ note))
               end),
               "the description was never saved"

        AppReset.click_todo!(@source)

        assert AppReset.wait_for_view(&(&1.selected_uuid == source.uuid)),
               "clicking the source's row did not open it"

        {:ok, Map.merge(context, %{source: source, note: note})}
      end

      then_ "the link reads as the note's title", context do
        assert AppReset.wait_for_text?(@note), "the link should draw as \"#{@note}\""
        {:ok, context}
      end

      when_ "the link is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(inspect({:description_link, context.note}))
        {:ok, context}
      end

      then_ "the source stays open and the status line says why nothing opened", context do
        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: "That link is to a memex note" <> _}, view.status_message)
               end),
               "the status line said #{inspect(AppReset.view().status_message)}"

        assert AppReset.view().selected_uuid == context.source.uuid
        {:ok, context}
      end
    end

    # QA B-102, seen while building piece 2: the reader dropped a line's
    # leading spaces, so an indented line (a list item, a quote) lost its
    # indent. Text positions aren't readable from the script table (x is
    # always 0 there), so each line starts with a link and the two links'
    # press areas show where their lines start.
    scenario "an indented line keeps its indent" do
      given_ "a TODO whose second line is indented, each line starting with a link",
             context do
        AppReset.reset!()
        source = AppReset.todo!(@source)
        first = AppReset.todo!("Fix the leaking tap")
        second = AppReset.todo!("Pay the electricity bill")

        TodoStore.update_todo(source.uuid, %{
          description:
            "[x](memex://#{first.uuid}) first line\n    [y](memex://#{second.uuid}) indented"
        })

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == source.uuid and &1.data =~ second.uuid))
               end),
               "the description was never saved"

        AppReset.click_todo!(@source)

        assert AppReset.wait_for_view(&(&1.selected_uuid == source.uuid)),
               "clicking the source's row did not open it"

        {:ok, Map.merge(context, %{first: first, second: second})}
      end

      then_ "the second line's link starts four characters right of the first's", context do
        assert AppReset.wait_for_text?("indented")
        Process.sleep(300)
        first_left = link_left(context.first.uuid)
        second_left = link_left(context.second.uuid)

        assert second_left > first_left + 20,
               "the indented line starts at x=#{second_left}, the first at x=#{first_left}"

        {:ok, context}
      end
    end

    # QA B-103: search matched the raw description, so "memex" (or a piece
    # of a uuid) found every TODO with a link, while the title the pane
    # shows for a link found nothing.
    scenario "search reads a link as the pane draws it" do
      given_ "a TODO whose description links another under a stale name", context do
        AppReset.reset!()
        source = AppReset.todo!(@source)
        target = AppReset.todo!(@target)

        TodoStore.update_todo(source.uuid, %{
          description: "see [a stale name](memex://#{target.uuid}) first"
        })

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == source.uuid and &1.data =~ target.uuid))
               end),
               "the description was never saved"

        {:ok, Map.merge(context, %{source: source, target: target})}
      end

      when_ "\"memex\" is typed into the search box", context do
        Keyboard.type("/")
        Process.sleep(300)
        Keyboard.type("memex")
        {:ok, context}
      end

      then_ "the link's markup matches nothing", context do
        assert AppReset.wait_for_todos(&(&1.search == "memex")),
               "the search box never published \"memex\""

        refute Enum.any?(AppReset.todos().visible, &(&1.uuid == context.source.uuid)),
               "\"memex\" found the source through its link markup"

        {:ok, context}
      end

      when_ "the search is replaced with a word of the target's current title", context do
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.type("idea")
        {:ok, context}
      end

      then_ "the source is found through its link, as well as the target itself", context do
        assert AppReset.wait_for_todos(&(&1.search == "idea")),
               "the search box never published \"idea\""

        uuids = Enum.map(AppReset.todos().visible, & &1.uuid)

        assert context.source.uuid in uuids,
               "\"idea\" didn't find the source, whose link reads \"#{@target}\""

        assert context.target.uuid in uuids
        {:ok, context}
      end

      when_ "the search is replaced with the link's stale stored text", context do
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.type("stale")
        {:ok, context}
      end

      then_ "the stale text, which the pane doesn't show, matches nothing", context do
        assert AppReset.wait_for_todos(&(&1.search == "stale")),
               "the search box never published \"stale\""

        refute Enum.any?(AppReset.todos().visible, &(&1.uuid == context.source.uuid)),
               "\"stale\" found the source through text the pane doesn't draw"

        {:ok, context}
      end
    end
  end

  defp link_left(uuid) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})
    id = inspect({:description_link, uuid})

    element =
      Enum.find(elements, &((Map.get(&1, "raw_id") || Map.get(&1, :raw_id)) == id)) ||
        flunk("no link registered for #{uuid}")

    bounds = Map.get(element, "bounds") || Map.get(element, :bounds)
    Map.get(bounds, "left") || Map.get(bounds, :left)
  end
end
