defmodule TodoMe.ResizeKeepsTodoMenuLiveSpex do
  @moduledoc """
  A window resize keeps the TODO menu's cursor rows live. Since T-97 they
  are rows of the one menu behind the band's three dots, which the bar draws
  itself; this spex keeps the route.

  The bug it was written for (QA B-457, shift 20261019-072001) was in the
  icon menu the dots replaced: a resize re-initialised it from the rows it
  was first built with (at boot, no cursor, so greyed), and with a TODO open
  Open, Edit, Complete / reopen and Delete stayed greyed and a press on Edit
  did nothing. The one menu draws its rows from the current cursor each time it opens; the route stays
  so a resize can never bring that back.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @title "Write TodoMe spex"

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

  spex "TODO menu after a resize",
    description: "Edit TODO in the menubar still edits after the window is resized",
    tags: [:menubar, :resize, :mouse] do
    scenario "a TODO open, the window shrunk and grown again" do
      given_ "a TODO opened by a row press", context do
        AppReset.reset!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(800)
        assert AppReset.wait_for_text?(@title)
        Process.sleep(300)
        AppReset.click_todo!(@title)
        uuid = AppReset.todo!(@title).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "pressing #{inspect(@title)} did not open it"

        Process.sleep(400)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "the window is resized and the dots → Edit pressed", context do
        ViewportResizer.resize(800, 500)
        Process.sleep(1_000)
        ViewportResizer.resize(1680, 1005)
        Process.sleep(1_000)
        AppReset.press_element!(:main_menu_button)
        Process.sleep(600)
        AppReset.press_element!({:main_menu_row, :edit_todo})
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the editor is open on that TODO", context do
        view = AppReset.wait_for_view(&(&1.editing? && &1))

        if !view do
          flunk("Edit TODO did nothing after the resize: #{inspect(AppReset.view())}")
        end

        assert view.selected_uuid == context.uuid
        {:ok, context}
      end
    end
  end
end
