defmodule TodoMe.DoubleClickTagChipSpex do
  @moduledoc """
  A double-click on a chosen tag's chip removes that one label, as a click
  does, in the details editor and in the New TODO dialog.

  From QA B-324 (shift 20261017-053001, P2-03 pass 2): the first press
  removed the chip and the chips after it slid left, so the next chip lay
  under the pointer and the second press removed that label too. Same
  family as B-323 (a blocker's ×) and B-155 (a dropdown pick).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Fix the leaking tap"
  @new_title "Chip double-click spex"
  # Labels of one length (the font is monospaced), so once the first chip
  # goes the second is drawn exactly where the first one was.
  @first "alpha"
  @second "bravo"
  @markers ["#TODO", "TODO", "#todo", "todo"]

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  # The user's labels, in storage order: not the TODO marker, not an ISO day.
  defp labels(todos, title) do
    case Enum.find(todos.all, &(&1.title == title)) do
      %{tags: tags} ->
        Enum.reject(tags, &(&1 in @markers or Regex.match?(~r/^\d{4}-\d{2}-\d{2}$/, &1)))

      nil ->
        nil
    end
  end

  defp type_two_labels! do
    Keyboard.type(@first)
    Keyboard.chord(:key_enter)
    Process.sleep(300)
    Keyboard.type(@second)
    Keyboard.chord(:key_enter)
    Process.sleep(500)
  end

  defp double_click_first_chip! do
    {x, y} = AppReset.click_element_at!(inspect({:tag_remove, @first}))
    Process.sleep(60)
    Probes.click(x, y)
    Process.sleep(900)
  end

  spex "A double-click on a tag chip removes one label",
    description: "the second press does not remove the chip that slid under it",
    tags: [:tags, :edit, :create, :double_click] do
    scenario "the details editor: two labels typed, the first chip double-clicked, saved" do
      given_ "\"#{@title}\" open in the editor with #{@first} and #{@second} typed as chips",
             context do
        AppReset.reset!()
        before = labels(AppReset.todos(), @title)
        AppReset.click_todo!(@title)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e opened no editor"
        Process.sleep(500)
        AppReset.focus_field!(:tag_editor)
        type_two_labels!()
        {:ok, Map.put(context, :before, before)}
      end

      when_ "the #{@first} chip is double-clicked and the editor saved", context do
        double_click_first_chip!()
        Probes.click_element("save_todo")
        {:ok, context}
      end

      then_ "only #{@first} went; #{@second} was saved", context do
        want = context.before ++ [@second]

        assert AppReset.wait_for_todos(&(labels(&1, @title) == want)),
               "labels now: #{inspect(labels(AppReset.todos(), @title))}, want #{inspect(want)}"

        {:ok, context}
      end
    end

    scenario "the New TODO dialog: two labels typed, the first chip double-clicked, created" do
      given_ "the New TODO dialog with #{@first} and #{@second} typed as chips", context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "n opened no dialog"
        assert AppReset.wait_for_on_screen?([:create_todo]), "the dialog is not on screen"
        AppReset.focus_field!(:tag_field)
        type_two_labels!()
        {:ok, context}
      end

      when_ "the #{@first} chip is double-clicked, a title typed and Create pressed", context do
        double_click_first_chip!()
        assert AppReset.view().dialog == :new_todo, "the double-click closed the dialog"
        AppReset.focus_field!(:title_field)
        Keyboard.type(@new_title)
        Process.sleep(300)
        Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the new TODO carries #{@second} alone", context do
        assert AppReset.wait_for_todos(&(labels(&1, @new_title) == [@second])),
               "labels now: #{inspect(labels(AppReset.todos(), @new_title))}"

        {:ok, context}
      end
    end
  end
end
