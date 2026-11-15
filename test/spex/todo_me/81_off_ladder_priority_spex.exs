defmodule TodoMe.OffLadderPrioritySpex do
  @moduledoc """
  QA B-134 (shift 20261014-103001): a priority off the pane's ladder (1, 2,
  3, 5 … 89) — flamelex's ran to 610, and another client can write any
  integer — showed on the card as "P144" while the details pane's Priority
  control was blank and its open list marked nothing.

  The P144 is planted by another client through Memelex; everything after
  that is a real click.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "An off-ladder priority in the details pane",
    description: "the pane names the priority the card shows, and a pick replaces it",
    tags: [:metadata, :priority, :memex] do
    scenario "a TODO another client gave P144" do
      given_ "\"Old idea\" holds priority 144, written by another client", context do
        AppReset.reset_view!()
        MemexSeeder.set_priority_as_another_client!("Old idea", 144)
        todo = AppReset.todo!("Old idea")
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "its row is clicked", context do
        AppReset.click_todo!("Old idea")

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.uuid end),
               "the row click didn't open Old idea"

        {:ok, context}
      end

      then_ "the pane's Priority control says P144 too, not only the card", context do
        # The card's badge is one "P144"; the control's label is the second.
        assert wait_for_count?("P144", 2),
               "\"P144\" is drawn #{count("P144")} time(s): the Priority control is blank"

        {:ok, context}
      end

      when_ "the Priority list is opened and P89 picked", context do
        # No priority, P1, P2, P3, P5, P8, P13, P21, P34, P55, P89, P144
        AppReset.choose_option!(:priority_select, 10)
        {:ok, context}
      end

      then_ "P89 is stored, and P144 is gone from the card and the control", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && AppReset.priority_of(todo) == 89
               end),
               "P89 was not stored"

        assert AppReset.wait_for_no_text_outside_history?("P144"),
               "\"P144\" is still drawn outside the history"

        AppReset.reset_view!()
        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  # How many rendered strings outside the History timeline are exactly `text`.
  defp count(text) do
    ScenicMcp.Query.rendered_text_list()
    |> Enum.reject(&(&1 =~ ~r/^\d{4}-\d\d-\d\d(?: \d\d:\d\d)?  \S/))
    |> Enum.count(&(&1 == text))
  end

  defp wait_for_count?(text, wanted, tries \\ 60) do
    cond do
      count(text) >= wanted -> true
      tries > 0 -> Process.sleep(50) && wait_for_count?(text, wanted, tries - 1)
      true -> false
    end
  end
end
