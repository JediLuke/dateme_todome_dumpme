defmodule TodoMe.CreateTodoSpex do
  @moduledoc """
  Creating a TODO through the dialog.

  This is the scenario pass 1 shipped green while the feature was unusable:
  the old spex asserted that the words "New TODO" were visible. This one types
  a whole title, checks every character arrived, and checks the record exists.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Buy a new watering can"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Creating a TODO",
    description: "the dialog collects and saves a record",
    tags: [:create] do
    scenario "typing a title and creating" do
      when_ "the dialog is opened with n", context do
        Keyboard.type("n")
        Process.sleep(900)
        {:ok, context}
      end

      then_ "the dialog is up and the view store knows it" do
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        assert AppReset.wait_for_text?("New TODO")

        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo]),
               "the dialog is not on screen"

        :ok
      end

      when_ "a multi-character title is typed", context do
        Keyboard.type(@title)
        Process.sleep(700)
        {:ok, context}
      end

      then_ "every character arrived, not just the first" do
        # The pass-1 dialog lost focus after one keystroke; this assertion is
        # the regression test for that.
        assert AppReset.wait_for_text?(@title)
        :ok
      end

      when_ "Create is clicked", context do
        Probes.click_element("create_todo")
        Process.sleep(800)
        {:ok, context}
      end

      then_ "the TODO exists in the store exactly once" do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.count(todos.all, &(&1.title == @title)) == 1
               end)

        # Buttons in this fork send both :btn_pressed and :click; if both were
        # acted on there would be two records here.
        assert Enum.count(AppReset.todos().all, &(&1.title == @title)) == 1
        :ok
      end

      then_ "the dialog has closed and the new TODO is on screen" do
        assert AppReset.wait_for_view(fn view -> view.dialog == nil end)
        assert AppReset.wait_for_text?(@title)
        :ok
      end
    end

    scenario "a blank title is refused" do
      when_ "the dialog is opened and Create clicked with nothing typed", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        Process.sleep(900)
        Probes.click_element("create_todo")
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the dialog stays open and says why" do
        assert AppReset.view().dialog == :new_todo
        # Not "Title": that is the field's own label, on screen before the
        # press, so it proved nothing (QA B-124).
        assert AppReset.wait_for_text?("Title is required"),
               "the refused Create left the dialog open without saying why"

        :ok
      end

      # The Create press blurred the title, and nothing gave it back: the
      # next keystrokes went nowhere (QA B-115).
      when_ "a title is typed straight after, and Enter pressed", context do
        Keyboard.type("Typed after the refusal")
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the title had the keyboard: the TODO is created" do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Typed after the refusal"))
               end),
               "no TODO \"Typed after the refusal\": " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        :ok
      end
    end

    scenario "cancelling discards the draft" do
      when_ "a title is typed and escape pressed", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        Process.sleep(900)
        Keyboard.type("this should never be saved")
        Process.sleep(400)
        Probes.send_keys("escape", [])
        Process.sleep(600)
        {:ok, context}
      end

      then_ "nothing was created and the dialog is gone" do
        assert AppReset.wait_for_view(fn view -> view.dialog == nil end)

        refute Enum.any?(AppReset.todos().all, &(&1.title == "this should never be saved"))
        :ok
      end

      # Esc parks the draft and the next `n` restores it (QA Q-006; spex 54
      # proves the restore). Cancel is the way to throw it away.
      then_ "reopening brings the draft back, and Cancel throws it away" do
        Keyboard.type("n")
        Process.sleep(900)
        Probes.click_element("cancel_todo")
        Process.sleep(600)
        assert AppReset.wait_for_view(fn view -> view.dialog == nil end)

        refute Enum.any?(AppReset.todos().all, &(&1.title == "this should never be saved"))
        :ok
      end
    end
  end
end
