defmodule TodoMe.ParkedParentQuerySpex do
  @moduledoc """
  A New TODO draft parked by a click outside keeps what "Make subtask of…"
  held, as it keeps a half-typed tag: reopening shows the query and its
  candidates again, and a pick then links the TODO.

  From QA B-212 (shift 20261015-120001): the half-typed tag came back but
  the parent query was wiped on close and on open. Typed with real key
  presses; the dialog, the scrim and the row are pressed by mouse.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Plan the cobalt expedition"
  @child "Parked cobalt child"
  @heading "Make subtask of — click to choose"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp open_dialog! do
    AppReset.click_element_at!(:new_todo)
    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
    assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
    Process.sleep(400)
  end

  defp subtask_of(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(link.kind) == "subtask_of", do: link.uuid
    end)
  end

  spex "A parked draft keeps its Make subtask of… query",
    description: "a click outside and New TODO again bring the query and its candidates back",
    tags: [:create, :subtasks] do
    scenario "a query typed, the draft parked by a click outside, then reopened" do
      given_ "a title and a parent query typed in the New TODO dialog", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        open_dialog!()
        Keyboard.type(@child)
        Process.sleep(200)
        AppReset.click_element_at!(:parent_field)
        Process.sleep(300)
        Keyboard.type("cobalt")
        assert AppReset.wait_for_text?(@heading), "the query listed no TODOs"
        {:ok, Map.put(context, :parent, AppReset.todo!(@parent))}
      end

      when_ "a click outside parks the draft, and New TODO reopens it", context do
        # Far left, low: the scrim, well clear of the panel and the column.
        Probes.click(40, 900)
        assert AppReset.wait_for_view(&(&1.dialog == nil)), "the click outside did not close it"
        Process.sleep(600)
        open_dialog!()
        {:ok, context}
      end

      then_ "the query and its candidates are back", context do
        assert AppReset.wait_for_text_matching?(~r/^cobalt$/),
               "the reopened field does not hold \"cobalt\""

        assert AppReset.wait_for_text?(@heading), "the reopened draft lists no candidates"
        {:ok, context}
      end

      when_ "the first candidate is pressed, then Create", context do
        AppReset.click_element_at!(:similar_todo_0)
        assert AppReset.wait_for_text?("↳ " <> @parent), "the press picked no parent"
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
               "no subtask of #{inspect(@parent)}: " <>
                 inspect(Enum.find(AppReset.todos().all, &(&1.title == @child)))

        {:ok, context}
      end
    end
  end
end
