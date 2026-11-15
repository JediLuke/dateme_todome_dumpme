defmodule TodoMe.MakeSubtaskOfSpex do
  @moduledoc """
  The New TODO dialog's own "Make subtask of…" field: three or more
  characters list the TODOs the draft could hang off, beside the dialog in
  the similar titles' place; a press on one makes the draft its subtask
  ("↳ <parent>" by the heading), and Create links it. Esc hides only the
  list.

  From QA Q-025 piece b (the user's answer: a way to make a TODO a subtask
  "when creating it", next to piece a's "New subtask…" in the pane). Typed
  with real key presses; the dialog is opened and the row picked by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @parent "Plan the cobalt expedition"
  @child "Hire the cobalt guide"
  @kept "Write the cobalt packing list"
  @unmatched_child "Pack the cobalt lantern"
  @unpicked_child "Book the cobalt ferry"
  @heading_child "Fetch the cobalt maps"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp open_dialog_and_type!(title) do
    AppReset.reset_view!()
    assert AppReset.wait_for_text?(@parent)
    Process.sleep(300)
    AppReset.click_element_at!(:new_todo)

    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)),
           "pressing New TODO did not open the dialog"

    assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
    Process.sleep(300)
    Keyboard.type(title)
    Process.sleep(200)
  end

  defp type_parent_query!(query) do
    AppReset.click_element_at!(:parent_field)
    Process.sleep(300)
    Keyboard.type(query)

    assert AppReset.wait_for_text?("Make subtask of — click to choose"),
           "typing #{inspect(query)} into Make subtask of… listed no TODOs"
  end

  spex "Make subtask of… in the New TODO dialog",
    description: "a TODO picked in the dialog's own field becomes the new TODO's parent",
    tags: [:subtasks, :create] do
    scenario "a picked TODO becomes the parent, and Create links it" do
      given_ "a title is typed in the New TODO dialog", context do
        open_dialog_and_type!(@child)
        {:ok, Map.put(context, :parent, AppReset.todo!(@parent))}
      end

      when_ "Make subtask of… is given a query and its first row pressed", context do
        type_parent_query!("cobalt exped")
        Process.sleep(200)
        AppReset.click_element_at!(:similar_todo_0)
        {:ok, context}
      end

      then_ "the dialog names the parent and the list is gone", context do
        assert AppReset.wait_for_text?("↳ " <> @parent),
               "the pressed row did not become the dialog's parent"

        assert AppReset.wait_for_no_text?("Make subtask of — click to choose"),
               "the candidates stayed up after the pick"

        assert AppReset.view().dialog == :new_todo
        {:ok, context}
      end

      # QA B-190: the press blurred the field and nothing took the keyboard.
      when_ "typing goes on after the press, then Esc", context do
        Process.sleep(600)
        # Not "cobalt": the list never offers the parent already picked.
        Keyboard.type("water the")
        {:ok, context}
      end

      then_ "the field took the typing and listed TODOs again", context do
        assert AppReset.wait_for_text?("Make subtask of — click to choose"),
               "after a pick by mouse no field had the keyboard"

        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_no_text?("Make subtask of — click to choose")
        {:ok, context}
      end

      when_ "Create is pressed", context do
        Process.sleep(600)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "storage holds the new TODO under the picked parent", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.title == @child and subtask_of(&1) == context.parent.uuid)
                 )
               end),
               "no subtask of #{inspect(@parent)} was created: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == @child)))

        assert AppReset.wait_for_view(&(&1.dialog == nil)), "the dialog stayed open"
        {:ok, context}
      end
    end

    scenario "Esc hides only the candidates" do
      given_ "Make subtask of… lists candidates", context do
        open_dialog_and_type!(@kept)
        type_parent_query!("cobalt exped")
        {:ok, context}
      end

      when_ "Esc is pressed once", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the list is gone, the dialog and its title stay, and no parent was set",
            context do
        assert AppReset.wait_for_no_text?("Make subtask of — click to choose"),
               "Esc left the candidates up"

        Process.sleep(200)
        assert AppReset.view().dialog == :new_todo, "one Esc closed the whole dialog"
        assert AppReset.wait_for_no_text?("↳ " <> @parent)
        {:ok, context}
      end

      when_ "Create is pressed", context do
        Process.sleep(600)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "storage holds a top-level TODO with the typed title", context do
        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn todo -> todo.title == @kept end)),
               "no TODO #{inspect(@kept)} was created: " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        kept = Enum.find(AppReset.todos().all, &(&1.title == @kept))
        assert subtask_of(kept) == nil, "it was made a subtask: #{inspect(kept.links)}"
        {:ok, context}
      end
    end

    # QA B-189: Esc cleared the field only while it listed something; a
    # query matching nothing went with the whole dialog.
    scenario "Esc clears a query that matches nothing, and keeps the dialog" do
      given_ "Make subtask of… holds a query that matches no TODO", context do
        open_dialog_and_type!(@unmatched_child)
        AppReset.click_element_at!(:parent_field)
        Process.sleep(300)
        Keyboard.type("zzqx")
        Process.sleep(400)
        {:ok, context}
      end

      when_ "Esc is pressed once", context do
        Keyboard.chord(:key_esc)
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the dialog is still open and the query is gone", context do
        assert AppReset.view().dialog == :new_todo, "one Esc closed the whole dialog"
        assert AppReset.wait_for_no_text?("zzqx"), "Esc left the query in the field"
        {:ok, context}
      end
    end

    # QA B-188: Create made a top-level TODO while the field still held a
    # query whose candidates were on screen, dropping the parent silently.
    scenario "Create with a query typed but no row picked asks for a pick" do
      given_ "Make subtask of… lists candidates, none picked", context do
        open_dialog_and_type!(@unpicked_child)
        type_parent_query!("cobalt exped")
        {:ok, Map.put(context, :parent, AppReset.todo!(@parent))}
      end

      when_ "Create is pressed", context do
        Process.sleep(600)
        AppReset.click_element_at!(:create_todo)
        Process.sleep(800)
        {:ok, context}
      end

      then_ "nothing is created, the dialog stays and says why", context do
        refute Enum.any?(AppReset.todos().all, &(&1.title == @unpicked_child)),
               "Create made a TODO and dropped the typed parent query"

        assert AppReset.view().dialog == :new_todo, "the dialog closed"
        assert AppReset.wait_for_text?("Pick a parent"), "no message said why"
        {:ok, context}
      end

      when_ "the first row is pressed, then Create", context do
        AppReset.click_element_at!(:similar_todo_0)
        assert AppReset.wait_for_text?("↳ " <> @parent)
        assert AppReset.wait_for_no_text?("Pick a parent"), "the refusal outlived the pick"
        Process.sleep(600)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "storage holds it under the picked parent", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.title == @unpicked_child and subtask_of(&1) == context.parent.uuid)
                 )
               end),
               "no subtask of #{inspect(@parent)} was created"

        {:ok, context}
      end
    end

    # QA B-198: the column's heading and the gaps between its rows lie
    # outside the panel, over the scrim, so a press there closed the dialog
    # and lost the query. Thirty bulk rows give five candidates; the fixture
    # is put back after.
    scenario "a press on the candidates' heading keeps the dialog and the query" do
      given_ "Make subtask of… lists five candidates beside the panel", context do
        MemexSeeder.reset_with_bulk!(30)
        AppReset.reset_view!()
        assert AppReset.wait_for_text?("Bulk row 001")
        Process.sleep(300)
        AppReset.click_element_at!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo))
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
        Process.sleep(300)
        Keyboard.type(@heading_child)
        Process.sleep(200)
        type_parent_query!("bulk row")
        assert AppReset.wait_for_on_screen?([:similar_todo_4])
        {:ok, context}
      end

      when_ "the column's heading, above its first row, is pressed", context do
        # The dialog's semantic bounds are screen coordinates.
        {x, y, _w, _h} = bounds(:similar_todo_0)
        Process.sleep(300)
        ScenicMcp.Probes.click(round(x + 40), round(y - 12))
        Process.sleep(700)
        {:ok, context}
      end

      then_ "the dialog stays, and Enter still picks the first row", context do
        assert AppReset.view().dialog == :new_todo,
               "a press on the candidates' heading closed the dialog"

        assert AppReset.wait_for_no_text?("↳ Bulk row"),
               "the press landed on a row and picked it: re-aim this spex"

        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_text_matching?(~r/^↳ Bulk row \d+$/),
               "after the press Enter picked nothing: the field lost its query or the keyboard"

        Process.sleep(600)
        AppReset.click_element_at!(:create_todo)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @heading_child and subtask_of(&1) != nil))
               end),
               "no subtask #{inspect(@heading_child)} was created"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  # An element's semantic bounds, `{left, top, width, height}`.
  defp bounds(id) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        (Map.get(e, "raw_id") || Map.get(e, :raw_id)) in [id, to_string(id)]
      end)

    b = Map.get(element, "bounds") || Map.get(element, :bounds)
    get = fn key -> Map.get(b, key) || Map.get(b, to_string(key)) end
    {get.(:left), get.(:top), get.(:width), get.(:height)}
  end

  defp subtask_of(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(link.kind) == "subtask_of", do: link.uuid
    end)
  end
end
