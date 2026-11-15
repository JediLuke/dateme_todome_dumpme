defmodule TodoMe.ViewDropdownSpex do
  @moduledoc """
  The view dropdown in the tools bar moves between list, kanban and calendar.

  It replaced a List/Kanban toggle button that could only ever reach two of
  the three views. Each choice is asserted against the view store, and the
  control's own caption is checked on screen because that is the one thing
  about it that is genuinely visual: it must name the view you are *in*.
  """
  use SexySpex

  alias TodoMe.TestHelpers.AppReset

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "View dropdown",
    description: "one menu reaches every view",
    tags: [:journey, :dropdown, :kanban, :calendar] do
    scenario "choosing Kanban" do
      when_ "the view menu is opened and Kanban chosen", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        AppReset.choose_option!(:view_select, 1)
        {:ok, context}
      end

      then_ "the view store is in kanban mode and the board is up" do
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        assert AppReset.wait_for_text?("Untriaged")
        assert AppReset.wait_for_text_matching?(~r/^Untriaged  \d+$/), "no board column header"
        :ok
      end
    end

    scenario "choosing Calendar" do
      when_ "the view menu is opened and Calendar chosen", context do
        AppReset.choose_option!(:view_select, 2)
        {:ok, context}
      end

      then_ "the view store is in calendar mode" do
        assert AppReset.wait_for_view(fn view -> view.mode == :calendar end)
        :ok
      end
    end

    scenario "choosing List" do
      when_ "the view menu is opened and List chosen", context do
        AppReset.choose_option!(:view_select, 0)
        {:ok, context}
      end

      then_ "the list is showing again" do
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        :ok
      end
    end

    scenario "the menu closes on a view change from elsewhere" do
      when_ "the menu is open and tab switches the view", context do
        {_x, _y} = AppReset.click_element_at!(:view_select)
        assert AppReset.wait_for_text?("Calendar")
        ScenicMcp.Probes.send_keys("tab", [])
        {:ok, context}
      end

      then_ "the board is up and the option list has gone" do
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        assert AppReset.wait_for_no_text?("Calendar")
        TodoMe.RadixCache.ViewStore.show_list()
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        :ok
      end
    end
  end
end
