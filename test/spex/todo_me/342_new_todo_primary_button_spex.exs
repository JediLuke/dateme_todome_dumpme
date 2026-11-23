defmodule TodoMe.NewTodoPrimaryButtonSpex do
  @moduledoc """
  The band's "+ New TODO" is the primary button (shell spec §2 item 5, §3,
  §7 item 2; T-95 part 1a): it reads "+ New TODO", and a press on it opens
  the dialog from every view. With a dialog up the scrim covers the band, so
  a press where the button is drawn opens nothing: under the delete confirm
  it is a press on the scrim, which answers the question No (shell spec §4,
  U-159).

  The button is pressed by its registered bounds (`press_element!`); the
  checks are the view store and the collection.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp open_from!(mode, key) do
    AppReset.reset_view!()

    case key do
      nil -> :ok
      :key_tab -> Keyboard.chord(:key_tab)
      text -> Keyboard.type(text)
    end

    assert AppReset.wait_for_view(&(&1.mode == mode)), "could not reach #{mode}"
    assert AppReset.wait_for_text?("+ New TODO"), "the band does not read + New TODO"

    AppReset.press_element!(:new_todo)

    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)),
           "a press on + New TODO in #{mode} did not open the dialog"

    # The view names the dialog before the dialog has drawn and asked for
    # the keyboard (`NewTodoDialog` requests keys after its push): under a
    # busy night's load an Esc sent at once went to nobody (U-154). Wait
    # for its buttons, as a user's eye would, then press it.
    assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo]),
           "New TODO's buttons never drew in #{mode}"

    Process.sleep(300)
    Keyboard.chord(:key_esc)
    assert AppReset.wait_for_view(&(&1.dialog == nil)), "Esc did not close New TODO in #{mode}"
  end

  spex "+ New TODO opens the dialog by mouse",
    description: "the primary button in the band opens New TODO from every view",
    tags: [:create, :toolbar] do
    scenario "pressed in the list, the board and the calendar" do
      when_ "+ New TODO is pressed in each view", context do
        open_from!(:list, nil)
        open_from!(:kanban, :key_tab)
        open_from!(:calendar, "c")
        {:ok, context}
      end

      then_ "nothing was created by opening and closing it" do
        assert length(AppReset.todos().all) == 9
        :ok
      end
    end

    scenario "with a confirm up, a press where the button is opens nothing and keeps the TODO" do
      given_ "the list's cursor TODO is asked about with x", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_view(&(&1.focus == :list and &1.mode == :list))
        TodoMe.RadixCache.TodoStore.set_cursor(AppReset.todo!("Cancelled thing").uuid)
        AppReset.todos()
        Keyboard.type("x")

        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)),
               "x did not ask to delete"

        assert AppReset.wait_for_on_screen?([:confirm_delete_no, :confirm_delete_yes]),
               "the confirm's buttons never drew"

        # Past the confirm's opening-press guard (for 500 ms after it opens a
        # scrim press is taken for the opening double-click's second and
        # ignored): this press must be read as the press it is, whatever the
        # machine's load (U-159).
        Process.sleep(700)
        {:ok, context}
      end

      when_ "the point where + New TODO is drawn is pressed", context do
        {x, y} = AppReset.element_point!(:new_todo)
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "the press landed on the scrim: the confirm closed as a No" do
        assert AppReset.wait_for_view(&(&1.dialog != :confirm_delete)),
               "the press on the scrim left the confirm up"

        Process.sleep(300)
        view = AppReset.view()

        assert view.dialog == nil,
               "the press reached the band: #{inspect(view.dialog)}"

        :ok
      end

      then_ "nothing was deleted or created" do
        todos = AppReset.todos().all
        assert length(todos) == 9, "the collection holds #{length(todos)} TODOs, not 9"

        assert Enum.any?(todos, &(&1.title == "Cancelled thing")),
               "Cancelled thing is gone after a No"

        :ok
      end
    end
  end
end
