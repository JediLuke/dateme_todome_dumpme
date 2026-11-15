defmodule TodoMe.PanePriorityHintsSpex do
  @moduledoc """
  The details pane's Priority list labels its two ends as the New TODO
  dialog's does: "P1 — now" and "P89 — someday".

  From QA B-341 (shift 20261017-110001): the pane, where priorities are
  changed most, read "P1" … "P89" with no hint of which end is urgent, while
  the dialog's same ladder said so.
  """
  use SexySpex

  alias TodoMe.TestHelpers.AppReset

  @title "Water the plants"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "The pane's Priority list says which end is urgent",
    description: "P1 — now and P89 — someday, as in the New TODO dialog",
    tags: [:details, :priority] do
    scenario "a P1 TODO's pane, its Priority box, then P89 picked" do
      given_ "\"#{@title}\" (P1) open in the pane", context do
        AppReset.reset!()
        AppReset.click_todo!(@title)
        assert AppReset.wait_for_on_screen?([:priority_select])
        {:ok, context}
      end

      then_ "the closed box reads \"P1 — now\"", context do
        assert AppReset.wait_for_text_matching?(~r/^P1 — now$/)
        {:ok, context}
      end

      when_ "the last rung of the Priority list is picked", context do
        AppReset.choose_option!(:priority_select, 10)
        {:ok, context}
      end

      then_ "the TODO is P89 and the box reads \"P89 — someday\"", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.title == @title))
                 todo && priority_of(todo) == 89
               end)

        assert AppReset.wait_for_text_matching?(~r/^P89 — someday$/)
        {:ok, context}
      end
    end
  end

  defp priority_of(%{meta: [meta | _rest]}) when is_map(meta), do: Map.get(meta, "priority")
  defp priority_of(_todo), do: nil
end
