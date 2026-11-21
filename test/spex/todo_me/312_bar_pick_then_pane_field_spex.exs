defmodule TodoMe.BarPickThenPaneFieldSpex do
  @moduledoc """
  A press on a search-bar suggestion gives the bar its keyboard back 80 ms
  later (the press also blurs the field, in either order). A press on the
  details pane's "+ add a subtask…" inside that wait keeps the keyboard, and
  what you type then goes into the subtask field.

  From QA B-429 (shift 20261018-224001; B-428's mirror, left as a lead):
  `:refocus_search` focused the bar without asking whether anything had
  taken the keys since, so the subtask's text went into the search. On a
  busy machine the window is the bar's lag, not 80 ms. Typed with real key
  presses; the suggestion and the field are pressed by mouse.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Water the plants"
  @child "pears"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp screen_point!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  # The spex boundary can't see Core: read the subtask_of link off the snapshot.
  defp parent_uuid(todo) do
    Enum.find_value(todo.links || [], fn link ->
      is_map(link) and to_string(Map.get(link, :kind)) == "subtask_of" and link.uuid
    end)
  end

  spex "A pane field pressed just after a bar suggestion keeps the keys",
    description: "status:in picked in the bar, then + add a subtask… 40 ms later",
    tags: [:search, :details, :subtasks, :focus, :mouse, :race] do
    scenario "Water the plants open, status:in typed into the search bar" do
      given_ "Water the plants open and the bar offering status:in…", context do
        AppReset.reset!()
        AppReset.reset_view!()
        TodoStore.set_sort(:default)
        # The reset leaves Title A-Z, where the parent is the last row:
        # `click_todo!` reads the row from the snapshot, so wait for the sort.
        assert AppReset.wait_for_todos(&(&1.sort == :default))
        Process.sleep(300)
        parent = AppReset.todo!(@parent)
        assert AppReset.wait_for_text?(@parent)
        AppReset.click_todo!(@parent)

        assert AppReset.wait_for_view(&(&1.selected_uuid == parent.uuid)),
               "the TODO did not open"

        assert AppReset.wait_for_on_screen?([:subtask_field])
        Process.sleep(300)
        {sx, sy} = screen_point!(:subtask_field)

        AppReset.focus_field!(:search_field)
        Process.sleep(200)
        Keyboard.type("status:in")
        assert AppReset.wait_for_text_matching?(~r/^status:in/), "the bar offered no status"
        Process.sleep(300)

        {:ok, Map.merge(context, %{subtask: {sx + 40, sy + 8}, uuid: parent.uuid})}
      end

      when_ "the first suggestion is pressed, the subtask field 40 ms later, pears typed",
            context do
        {sx, sy} = context.subtask
        # The popup sits under the bar (10..42 since T-95 part 2): its first row is 26 px tall.
        Probes.click(60, 44 + 13)
        Process.sleep(40)
        Probes.click(sx, sy)
        Process.sleep(600)
        Keyboard.type(@child)
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "pears is a subtask of Water the plants and the search never saw it", context do
        filed? =
          AppReset.wait_for_todos(fn todos ->
            Enum.any?(todos.all, &(&1.title == @child and parent_uuid(&1) == context.uuid))
          end)

        if not filed? do
          flunk(
            "no #{@child} subtask: the search reads #{inspect(AppReset.todos().search)} " <>
              "and focus is #{inspect(AppReset.view().focus)}: the bar took the keyboard back"
          )
        end

        # The press picked the suggestion: "status:in" alone would mean it
        # missed the popup and never armed the refocus (QA B-447).
        assert String.starts_with?(AppReset.todos().search, "status:in_progress"),
               "the suggestion press missed: the search reads #{inspect(AppReset.todos().search)}"

        refute AppReset.todos().search =~ @child
        {:ok, context}
      end
    end
  end
end
