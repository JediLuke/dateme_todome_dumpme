defmodule TodoMe.DoubleClickDialogParentPickSpex do
  @moduledoc """
  A double-click on a "Make subtask of…" row in the New TODO dialog picks
  that parent and leaves the dialog open: the rows close under the pointer,
  and the second press is the double-click's tail, not a press on the dim
  outside the panel.

  From QA B-330 (shift 20261017-064001, P2-03 pass 2, mouse only): the
  second press landed on the scrim and closed the dialog (the draft
  parked), so the TODO being written vanished mid-task.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Plan the cobalt expedition"
  @child "Charter the cobalt boat"
  @similar "Water the plants"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp screen_centre!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  spex "A double-clicked Make subtask of… row keeps the dialog open",
    description: "the pick holds the pointer; the scrim does not get the second press",
    tags: [:subtasks, :create, :double_click, :mouse] do
    scenario "double-click the first candidate, then Create" do
      given_ "a title is typed and Make subtask of… lists the parent", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@parent)
        Process.sleep(300)
        AppReset.click_element_at!(:new_todo)

        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)),
               "pressing New TODO did not open the dialog"

        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
        Process.sleep(300)
        Keyboard.type(@child)
        Process.sleep(200)
        AppReset.click_element_at!(:parent_field)
        Process.sleep(300)
        Keyboard.type("cobalt exped")

        assert AppReset.wait_for_text?("Make subtask of — click to choose"),
               "typing into Make subtask of… listed no TODOs"

        assert AppReset.wait_for_on_screen?([:similar_todo_0])
        Process.sleep(200)
        {:ok, Map.put(context, :point, screen_centre!(:similar_todo_0))}
      end

      when_ "the first row is double-clicked", context do
        {x, y} = context.point
        Probes.click(x, y)
        Process.sleep(60)
        Probes.click(x, y)
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the parent is picked and the dialog is still open", context do
        assert AppReset.wait_for_text?("↳ " <> @parent),
               "the pressed row did not become the dialog's parent"

        assert AppReset.wait_for_view(&(&1.dialog == :new_todo), 500),
               "the second press closed the dialog"

        {:ok, context}
      end

      when_ "Create is pressed", context do
        Process.sleep(200)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "storage holds the new TODO under the parent", context do
        parent = AppReset.todo!(@parent)

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @child and subtask_of(&1) == parent.uuid))
               end),
               "no #{inspect(@child)} under #{inspect(@parent)}"

        {:ok, context}
      end
    end

    scenario "double-click a similar title: it opens, and nothing in its pane" do
      given_ "a near-duplicate title lists a similar TODO", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@similar)
        Process.sleep(300)
        AppReset.click_element_at!(:new_todo)

        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)),
               "pressing New TODO did not open the dialog"

        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
        Process.sleep(300)
        Keyboard.type("Water the pla")

        assert AppReset.wait_for_text?("Similar TODOs — click to open"),
               "the near-duplicate title listed no similar TODO"

        assert AppReset.wait_for_on_screen?([:similar_todo_0])
        Process.sleep(200)
        # Left of the row's centre, where the opened pane draws its Planned
        # box (x 1050-1220 at 1680 wide); the centre lies past it.
        {x, y} = screen_centre!(:similar_todo_0)
        point = {x - 120, y}
        {:ok, Map.merge(context, %{point: point, similar: AppReset.todo!(@similar)})}
      end

      when_ "the similar row is double-clicked", context do
        {x, y} = context.point
        Probes.click(x, y)
        Process.sleep(60)
        Probes.click(x, y)
        Process.sleep(900)
        {:ok, context}
      end

      then_ "that TODO is open and no date picker opened under the pointer", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.similar.uuid)),
               "the similar row did not open its TODO"

        months =
          Enum.filter(
            ScenicMcp.Query.rendered_text_list(),
            &(&1 =~
                ~r/^(January|February|March|April|May|June|July|August|September|October|November|December) \d{4}$/)
          )

        assert months == [], "the second press opened a date picker: #{inspect(months)}"
        {:ok, context}
      end
    end
  end

  defp subtask_of(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(link.kind) == "subtask_of", do: link.uuid
    end)
  end
end
