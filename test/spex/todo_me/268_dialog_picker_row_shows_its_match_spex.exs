defmodule TodoMe.DialogPickerRowShowsItsMatchSpex do
  @moduledoc """
  The New TODO dialog's lists beside the panel (Similar TODOs, "Make
  subtask of…" and the description's `[[` picker) show the word a long
  title was listed for: the row reads "…Zanzibar spice order" instead of
  the title's first words cut at the row's edge. So does the "Enter
  picks:" line an 800×500 window draws instead of the column.

  From QA B-382 (shift 20261018-040001): shift 20261018-030001 fixed the
  details pane's pickers; the dialog's rows still drew `similar_title/2`,
  the title's start, so a TODO listed for its 31st word read "Filler word
  Filler word…". Typed with real keys; asserted on the drawn text runs.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @long String.duplicate("Filler word ", 30) <> "Zanzibar spice order"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  # Setup through the store, not the gesture under test.
  defp create!(title) do
    TodoStore.create_todo(%{title: title})
    assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == title end))
  end

  # The dialog open with the long TODO in the store and `title` typed.
  defp dialog_with!(title) do
    AppReset.reset!()
    AppReset.reset_view!()
    create!(@long)
    assert AppReset.wait_for_text?("Water the plants")
    Process.sleep(300)
    AppReset.click_element_at!(:new_todo)
    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "New TODO did not open"
    assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo])
    Process.sleep(300)
    Keyboard.type(title)
    Process.sleep(200)
  end

  defp press_field!(field) do
    AppReset.click_element_at!(field)
    Process.sleep(300)
  end

  defp zanzibar_runs,
    do: Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/Filler|Zanzibar/))

  # Through the stores: the draft is thrown away too.
  defp close_dialog!, do: AppReset.reset_view!()

  spex "The New TODO dialog's picker rows show the word they matched",
    description: "a long title listed for a deep word is drawn from that word",
    tags: [:create, :new_todo, :subtasks, :links] do
    scenario "a title typed lists the long TODO under Similar TODOs" do
      given_ "the dialog, with \"Zanzibar\" typed as the title", context do
        dialog_with!("Zanzibar")
        {:ok, context}
      end

      then_ "the Similar row reads from Zanzibar on", context do
        assert AppReset.wait_for_text?("Similar TODOs — click to open"),
               "the title listed no similar TODOs"

        assert AppReset.wait_for_text_matching?(~r/^…Zanzibar spice/),
               "no row shows Zanzibar: #{inspect(zanzibar_runs())}"

        close_dialog!()
        {:ok, context}
      end
    end

    scenario "\"zanzibar\" typed in Make subtask of…" do
      given_ "the dialog, with a title typed", context do
        dialog_with!("Child 268")
        {:ok, context}
      end

      when_ "Make subtask of… is pressed and \"zanzibar\" typed", context do
        press_field!(:parent_field)
        Keyboard.type("zanzibar")
        {:ok, context}
      end

      then_ "the listed row reads from Zanzibar on", context do
        assert AppReset.wait_for_text?("Make subtask of — click to choose"),
               "typing zanzibar listed no TODOs"

        assert AppReset.wait_for_text_matching?(~r/^…Zanzibar spice/),
               "no row shows Zanzibar: #{inspect(zanzibar_runs())}"

        close_dialog!()
        {:ok, context}
      end
    end

    scenario "\"[[zanzibar\" typed in the description" do
      given_ "the dialog, with a title typed", context do
        dialog_with!("Link 268")
        {:ok, context}
      end

      when_ "the description is pressed and \"see [[zanzibar\" typed", context do
        press_field!(:description_field)
        Keyboard.type("see [[zanzibar")
        {:ok, context}
      end

      then_ "the listed row reads from Zanzibar on", context do
        assert AppReset.wait_for_text?("Link to — click"), "[[zanzibar listed no TODOs"

        assert AppReset.wait_for_text_matching?(~r/^…Zanzibar spice/),
               "no row shows Zanzibar: #{inspect(zanzibar_runs())}"

        close_dialog!()
        {:ok, context}
      end
    end

    scenario "at 800×500 the Enter picks: line names the match" do
      given_ "an 800×500 window and the dialog, with a title typed", context do
        ViewportResizer.resize(800, 500)
        Process.sleep(900)
        dialog_with!("Tiny 268")
        {:ok, context}
      end

      when_ "Make subtask of… is pressed and \"zanzibar\" typed", context do
        press_field!(:parent_field)
        Keyboard.type("zanzibar")
        {:ok, context}
      end

      then_ "the line above the field shows Zanzibar", context do
        assert AppReset.wait_for_text_matching?(~r/^Enter picks: …Zanzibar spice/),
               "the line hides the match: #{inspect(zanzibar_runs())}"

        close_dialog!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(900)
        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
