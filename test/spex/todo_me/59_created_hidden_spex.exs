defmodule TodoMe.CreatedHiddenSpex do
  @moduledoc """
  QA B-023, Q-005's answer: "Keep the filter and say so in the status line
  ("Created "Call mum": hidden by the Top priority filter")".

  The default filter keeps only prioritised TODOs and the dialog's default
  priority is "No priority", so a quickly captured TODO vanished on Create
  with nothing but a bare "Created" to say it had worked.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  defp create_through_dialog!(title, how) do
    Keyboard.type("n")

    assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end),
           "n did not open the New TODO dialog"

    Process.sleep(500)
    Keyboard.type(title)
    Process.sleep(200)

    case how do
      :enter -> Keyboard.chord(:key_enter)
      :click -> Probes.click_element("create_todo")
    end

    assert AppReset.wait_for_todos(fn todos -> Enum.any?(todos.all, &(&1.title == title)) end),
           "#{how} did not create #{inspect(title)}"
  end

  defp assert_status!(expected) do
    assert AppReset.wait_for_view(fn view ->
             match?(%{text: ^expected}, view.status_message)
           end),
           "status line was #{inspect(AppReset.view().status_message)}, " <>
             "expected #{inspect(expected)}"
  end

  defp visible?(title), do: Enum.any?(AppReset.todos().visible, &(&1.title == title))

  spex "Created, but hidden",
    description: "the status line says when the filter or the search hides a new TODO",
    tags: [:dialog, :filter, :status] do
    scenario "the default Top priority filter hides a TODO with no priority" do
      given_ "the Top priority filter", context do
        AppReset.reset_view!()
        TodoStore.set_filter({:top_priority, 25})
        TodoStore.sync()
        {:ok, context}
      end

      when_ "a no-priority TODO is created with Enter", context do
        create_through_dialog!("Call mum", :enter)
        {:ok, context}
      end

      then_ "the status line says the filter hid it", context do
        assert_status!(~s(Created "Call mum": hidden by the Top priority filter))
        refute visible?("Call mum"), "the filter should still hide \"Call mum\""
        {:ok, context}
      end
    end

    # QA F-003 (T-63): a preset picked with the mouse writes its query into
    # the bar (B-103); the message names the preset the Filter box names,
    # not a search the user never typed.
    scenario "a Filter preset picked with the mouse hides it" do
      given_ "Top priority picked from the Filter box", context do
        AppReset.reset_view!()
        # Top priority is the Filter box's first option.
        AppReset.choose_option!(:filter_select, 0)

        assert AppReset.wait_for_todos(&(&1.search == "top:25")),
               "the preset did not write top:25 into the bar: " <>
                 inspect(AppReset.todos().search)

        {:ok, context}
      end

      when_ "a no-priority TODO is created by clicking Create", context do
        create_through_dialog!("Draft one", :click)
        {:ok, context}
      end

      then_ "the status line names the Top priority filter", context do
        assert_status!(~s(Created "Draft one": hidden by the Top priority filter))
        refute visible?("Draft one"), "the preset should still hide \"Draft one\""
        {:ok, context}
      end
    end

    scenario "a search hides it" do
      given_ "a search that matches no new title", context do
        AppReset.reset_view!()
        TodoStore.set_search("cobalt")
        TodoStore.sync()
        {:ok, context}
      end

      when_ "a TODO is created by clicking Create", context do
        create_through_dialog!("Post the parcel", :click)
        {:ok, context}
      end

      then_ "the status line says the search hid it", context do
        assert_status!(~s(Created "Post the parcel": hidden by the search))
        {:ok, context}
      end
    end

    scenario "a TODO the list shows gets a plain Created" do
      given_ "the All filter and no search", context do
        AppReset.reset_view!()
        {:ok, context}
      end

      when_ "a TODO is created", context do
        create_through_dialog!("Buy stamps", :enter)
        {:ok, context}
      end

      then_ "the status line says Created and the list shows it", context do
        assert_status!(~s(Created "Buy stamps"))
        assert visible?("Buy stamps"), "\"Buy stamps\" should be in the list"
        MemexSeeder.reset!()
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
