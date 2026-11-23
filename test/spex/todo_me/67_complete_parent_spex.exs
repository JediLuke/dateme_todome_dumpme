defmodule TodoMe.CompleteParentSpex do
  @moduledoc """
  Completing a TODO that still has open subtasks asks first: **Complete all**
  finishes it and every open TODO below it, **Just this one** finishes only
  it, and Cancel (or Esc) changes nothing. With no open subtasks it completes
  at once, as before, and reopening never asks.

  From INBOX U-008 item 6 (Q-014, the user's "ask each time"), built as QA
  B-076 piece 3b. Every complete route goes through the same question: the
  list's space and checkbox and the details pane's Complete button are driven
  here.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @top "Write TodoMe spex"
  @middle "draft the complete-parent spex"
  @bottom "list the complete-parent buttons"
  @bystander "Cancelled thing"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Complete a parent",
    description: "the confirm offers Complete all and Just this one, and each does what it says",
    tags: [:subtasks, :complete] do
    scenario "space on a parent asks, and Complete all finishes the subtree" do
      given_ "a three-level chain", context do
        {:ok, Map.merge(context, chain!())}
      end

      when_ "the top TODO is clicked and space is pressed", context do
        assert AppReset.wait_for_text?(@top)
        Process.sleep(300)
        AppReset.click_todo!(@top)
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.top.uuid))
        Process.sleep(400)
        Keyboard.chord(:key_space)
        {:ok, context}
      end

      then_ "the confirm asks, and nothing is done yet", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "space on a parent with open subtasks did not ask"

        assert AppReset.wait_for_text?("It has 2 open subtasks.")
        assert AppReset.wait_for_text?("Just this one")
        assert AppReset.wait_for_text?("Complete all")

        assert AppReset.wait_for_on_screen?([
                 :confirm_complete_no,
                 :confirm_complete_one,
                 :confirm_complete_all
               ]),
               "the confirm doesn't draw Cancel, Just this one and Complete all"

        # T-98: the confirm's keys were a status-bar hint; the bar draws none.
        assert AppReset.view().dialog == :confirm_complete, "the store has no confirm open"
        assert AppReset.key_hints() == [], "key hints drawn: #{inspect(AppReset.key_hints())}"

        assert statuses(context) == %{top: :open, middle: :open, bottom: :open}
        {:ok, context}
      end

      when_ "Complete all is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_all)
        {:ok, context}
      end

      then_ "all three are done, the bystander is untouched, and the dialog is gone", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 statuses(context) == %{top: "done", middle: "done", bottom: "done"}
               end),
               "after Complete all: #{inspect(statuses(context))}"

        assert status_of(@bystander) == "cancelled"
        assert AppReset.wait_for_view(&is_nil(&1.dialog))
        {:ok, context}
      end
    end

    scenario "the details pane's Complete asks too, and Just this one leaves the children open" do
      given_ "a three-level chain, its top open in the details pane", context do
        context = Map.merge(context, chain!())
        assert AppReset.wait_for_text?(@top)
        Process.sleep(300)
        AppReset.click_todo!(@top)
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.top.uuid))
        Process.sleep(400)
        {:ok, context}
      end

      when_ "Complete is pressed in the details pane", context do
        AppReset.click_element_at!(:complete_todo)
        {:ok, context}
      end

      then_ "the confirm asks", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "the details pane's Complete did not ask"

        assert statuses(context) == %{top: :open, middle: :open, bottom: :open}
        {:ok, context}
      end

      when_ "Just this one is pressed", context do
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_one)
        {:ok, context}
      end

      then_ "only the top is done", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 statuses(context) == %{top: "done", middle: :open, bottom: :open}
               end),
               "after Just this one: #{inspect(statuses(context))}"

        assert AppReset.wait_for_view(&is_nil(&1.dialog))
        {:ok, context}
      end

      when_ "the top, now done, is completed again from the pane", context do
        Process.sleep(300)
        AppReset.click_element_at!(:complete_todo)
        {:ok, context}
      end

      then_ "it reopens without asking", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 statuses(context) == %{top: :open, middle: :open, bottom: :open}
               end),
               "reopening: #{inspect(statuses(context))}"

        assert is_nil(AppReset.view().dialog), "reopening asked"
        {:ok, context}
      end
    end

    scenario "the checkbox asks; Esc and Cancel change nothing; Enter is Just this one" do
      given_ "a three-level chain", context do
        {:ok, Map.merge(context, chain!())}
      end

      when_ "the top's checkbox is clicked, then Esc", context do
        assert AppReset.wait_for_text?(@top)
        Process.sleep(300)
        AppReset.click_checkbox!(@top)

        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "the checkbox did not ask"

        Process.sleep(300)
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "the dialog closed and nothing changed", context do
        assert AppReset.wait_for_view(&is_nil(&1.dialog)), "Esc did not cancel"
        Process.sleep(300)
        assert statuses(context) == %{top: :open, middle: :open, bottom: :open}
        {:ok, context}
      end

      when_ "the checkbox is clicked again, then Cancel", context do
        Process.sleep(300)
        AppReset.click_checkbox!(@top)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete))
        Process.sleep(300)
        AppReset.click_element_at!(:confirm_complete_no)
        {:ok, context}
      end

      then_ "the dialog closed and nothing changed again", context do
        assert AppReset.wait_for_view(&is_nil(&1.dialog)), "Cancel did not close"
        Process.sleep(300)
        assert statuses(context) == %{top: :open, middle: :open, bottom: :open}
        {:ok, context}
      end

      # QA Q-022: Enter presses the ringed button; Shift+Tab rings Cancel.
      when_ "the checkbox is clicked again, then Shift+Tab and Enter", context do
        Process.sleep(300)
        AppReset.click_checkbox!(@top)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete))
        Process.sleep(300)
        Keyboard.chord(:key_tab, [:shift])
        Process.sleep(150)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "Enter on the ringed Cancel closed it and changed nothing", context do
        assert AppReset.wait_for_view(&is_nil(&1.dialog)), "Enter on Cancel left it up"
        Process.sleep(300)
        assert statuses(context) == %{top: :open, middle: :open, bottom: :open}
        {:ok, context}
      end

      when_ "the middle's checkbox is clicked, then Enter", context do
        Process.sleep(300)
        AppReset.click_checkbox!(@middle)
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete))
        assert AppReset.wait_for_text?("It has 1 open subtask.")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "Enter completed just the middle", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 statuses(context) == %{top: :open, middle: "done", bottom: :open}
               end),
               "after Enter: #{inspect(statuses(context))}"

        {:ok, context}
      end

      when_ "the bottom's checkbox is clicked (it has no subtasks)", context do
        Process.sleep(300)
        AppReset.click_checkbox!(@bottom)
        {:ok, context}
      end

      then_ "it is done at once, with no question", context do
        assert AppReset.wait_for_todos(fn _todos -> statuses(context).bottom == "done" end),
               "a leaf's checkbox: #{inspect(statuses(context))}"

        assert is_nil(AppReset.view().dialog)
        {:ok, context}
      end
    end

    scenario "Tab rings Complete all and Enter presses it" do
      given_ "a three-level chain", context do
        {:ok, Map.merge(context, chain!())}
      end

      when_ "the top's checkbox is clicked, then Tab and Enter", context do
        assert AppReset.wait_for_text?(@top)
        Process.sleep(300)
        AppReset.click_checkbox!(@top)

        assert AppReset.wait_for_view(&(&1.dialog == :confirm_complete)),
               "the checkbox did not ask"

        Process.sleep(300)
        Keyboard.chord(:key_tab)
        Process.sleep(150)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the whole chain is done", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 statuses(context) == %{top: "done", middle: "done", bottom: "done"}
               end),
               "Tab, Enter did not Complete all: #{inspect(statuses(context))}"

        {:ok, context}
      end
    end
  end

  # Setup, not the gesture under test: spex 29 drives the subtask field.
  defp chain! do
    AppReset.reset!()
    AppReset.reset_view!()
    top = AppReset.todo!(@top)
    TodoStore.add_subtask(top.uuid, @middle)
    middle = await_child!(top.uuid, @middle)
    TodoStore.add_subtask(middle.uuid, @bottom)
    bottom = await_child!(middle.uuid, @bottom)
    %{top: top, middle: middle, bottom: bottom}
  end

  defp await_child!(parent_uuid, title) do
    assert AppReset.wait_for_todos(fn todos ->
             Enum.any?(todos.all, &(&1.title == title and parent_uuid in parents(todos, &1.uuid)))
           end),
           "#{title} was never created under #{parent_uuid}"

    Enum.find(AppReset.todos().all, &(&1.title == title))
  end

  defp parents(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      nil -> :missing
      todo -> for %{kind: "subtask_of", uuid: parent} <- todo.links || [], do: parent
    end
  end

  # `:open` for anything not done, so "nothing changed" doesn't depend on
  # which open status a subtask was created with.
  defp statuses(context) do
    all = AppReset.todos().all

    Map.new([:top, :middle, :bottom], fn key ->
      uuid = Map.fetch!(context, key).uuid

      status =
        case Enum.find(all, &(&1.uuid == uuid)) do
          %{status: "done"} -> "done"
          nil -> :missing
          _open -> :open
        end

      {key, status}
    end)
  end

  defp status_of(title) do
    case Enum.find(AppReset.todos().all, &(&1.title == title)) do
      nil -> nil
      todo -> todo.status
    end
  end
end
