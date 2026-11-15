defmodule TodoMe.BlankTitleSpex do
  @moduledoc """
  Saving the details editor with a blank title, by keyboard and by mouse.

  From QA B-031 (shift 20261013-114001): Ctrl+S with the title emptied closed
  the editor and threw the draft away, description edits included, and said
  nothing. The store did refuse the write, but `TodoStore.write/2` put the
  error into the old snapshot before `publish/2` compared old and new, so a
  refused write that changed no data was never published.

  From QA B-116 (shift 20261014-062001): Save pressed by mouse on a blank
  title was refused, but the press had blurred the title, so no field had
  the keyboard: the corrected title typed next went nowhere.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "A blank title is refused without losing the edit",
    description: "the editor stays open, the status bar says why, and the draft can be fixed",
    tags: [:edit, :details, :keyboard, :validation] do
    scenario "Ctrl+S on a blank title, then a real title" do
      when_ "the title is emptied and Ctrl+S pressed", context do
        AppReset.reset_view!()
        AppReset.click_todo!("Old idea")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        Process.sleep(500)

        # A good save first, as in the repro: the refused write that follows
        # then changes no data, which is the case `publish/2` swallowed.
        Keyboard.chord(:key_e)
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        Keyboard.type(" x")
        Keyboard.chord(:key_s, [:ctrl])
        assert AppReset.wait_for_todos(fn t -> Enum.any?(t.all, &(&1.title == "Old idea x")) end)
        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        # Let every refresh from that save land, so nothing else is in flight.
        Process.sleep(1_500)

        Keyboard.chord(:key_e)
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.chord(:key_backspace)
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the store says why and the editor is still open", context do
        # The published snapshot, which is what the status bar draws, not
        # `TodoStore.sync/0`'s internal one: the bug lived between the two.
        assert AppReset.wait_for_todos(fn _ -> published_error() == "Title can't be blank" end),
               "the refused save was never published: the status bar has " <>
                 inspect(published_error())

        assert Enum.any?(AppReset.todos().all, &(&1.title == "Old idea x"))
        Process.sleep(500)

        assert AppReset.view().editing?,
               "a refused save closed the editor and threw the draft away"

        {:ok, context}
      end

      when_ "a title is typed into the same editor and saved", context do
        Keyboard.type("Old idea, renamed")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "it saves and the error clears", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Old idea, renamed")) and
                   published_error() == nil
               end),
               "after the refusal the title had no keyboard, or the error stuck: " <>
                 inspect(
                   {Enum.map(AppReset.todos().all, & &1.title), AppReset.todos().last_error}
                 )

        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        {:ok, context}
      end
    end

    scenario "Save pressed by mouse on a blank title, then a title typed" do
      when_ "the title is emptied and Save clicked", context do
        AppReset.reset_view!()
        AppReset.click_todo!("Write TodoMe spex")
        assert AppReset.wait_for_view(fn view -> view.selected_uuid != nil end)
        Process.sleep(500)

        Keyboard.chord(:key_e)
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        Keyboard.chord(:key_a, [:ctrl])
        Keyboard.chord(:key_backspace)
        Process.sleep(300)
        Probes.click_element("save_todo")

        assert AppReset.wait_for_todos(fn _ -> published_error() == "Title can't be blank" end),
               "the mouse Save was not refused: " <> inspect(published_error())

        Process.sleep(500)
        assert AppReset.view().editing?, "the refused Save closed the editor"
        {:ok, context}
      end

      # The press blurred the title, and the refusal left no field with the
      # keyboard, so this typing went nowhere (QA B-116).
      when_ "a title is typed straight after, and Ctrl+S pressed", context do
        Keyboard.type("Spex typed after the refusal")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "the title had the keyboard: the TODO is renamed and the editor closes" do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "Spex typed after the refusal"))
               end),
               "no TODO \"Spex typed after the refusal\": " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        assert AppReset.wait_for_view(fn view -> not view.editing? end)
        :ok
      end
    end
  end

  defp published_error do
    case Scenic.PubSub.get(:radix_todos) do
      %{last_error: error} -> error
      _none -> :unpublished
    end
  end
end
