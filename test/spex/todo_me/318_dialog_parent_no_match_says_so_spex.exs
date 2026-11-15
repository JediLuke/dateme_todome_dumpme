defmodule TodoMe.DialogParentNoMatchSaysSoSpex do
  @moduledoc """
  The New TODO dialog's "Make subtask of…" field, given a query no TODO
  matches, says so beside the dialog (`No TODO matches "…"`), as the
  details pane's "↳ make subtask of…" does. It used to draw nothing, and
  Create then asked to "Pick a parent from the list" with no list on
  screen.

  From QA B-439 (found with a 0-TODO memex, where every query matches
  nothing). Typed with real key presses; the dialog and its fields are
  pressed by mouse.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Hang this off nothing"
  @query "zzqxv"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "An unmatched Make subtask of… query says so",
    description: "the dialog's parent field shows No TODO matches, as the pane's does",
    tags: [:subtasks, :create] do
    scenario "a query that matches nothing is answered, and Create still asks" do
      given_ "a title is typed in the New TODO dialog", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_text?("Plan the cobalt expedition")
        Process.sleep(300)
        AppReset.click_element_at!(:new_todo)

        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)),
               "pressing New TODO did not open the dialog"

        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
        Process.sleep(300)
        Keyboard.type(@title)
        Process.sleep(200)
        {:ok, Map.put(context, :count, length(AppReset.todos().all))}
      end

      when_ "Make subtask of… is pressed and given a query no TODO matches", context do
        AppReset.click_element_at!(:parent_field)
        Process.sleep(300)
        Keyboard.type(@query)
        {:ok, context}
      end

      then_ "the dialog says no TODO matches it", context do
        assert AppReset.wait_for_text_matching?(~r/^No TODO matches "#{@query}"$/),
               "an unmatched Make subtask of… query drew no answer"

        {:ok, context}
      end

      when_ "Create is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:create_todo)
        {:ok, context}
      end

      then_ "nothing is made and the answer is still beside the field", context do
        assert AppReset.wait_for_text?("Pick a parent from the list"),
               "Create with an unmatched parent query was not refused"

        assert AppReset.wait_for_text_matching?(~r/^No TODO matches "#{@query}"$/),
               "the no-match answer went when Create was refused"

        assert length(AppReset.todos().all) == context.count
        assert AppReset.view().dialog == :new_todo
        {:ok, context}
      end
    end
  end
end
