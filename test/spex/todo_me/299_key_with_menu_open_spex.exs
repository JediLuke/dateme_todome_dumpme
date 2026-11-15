defmodule TodoMe.KeyWithMenuOpenSpex do
  @moduledoc """
  A key typed while a menubar menu is open closes the menu and then does
  what it does with no menu open: `n` opens the New TODO dialog, `/` goes to
  the search box and the letters after it are the search.

  From QA B-413 (shift 20261018-161001): the bar closed the menu and sent
  the key on while the menu still held the keyboard, so the menu took it and
  dropped it. The first key after opening a menu was lost; the second
  worked.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A key with a menubar menu open",
    description: "closes the menu and is not lost",
    tags: [:menubar, :keyboard] do
    scenario "n with the TODO menu open" do
      given_ "the TODO menu is open", context do
        AppReset.reset!()
        open_todo_menu!()
        {:ok, context}
      end

      when_ "n is typed", context do
        Keyboard.type("n")
        {:ok, context}
      end

      then_ "the menu is shut and the New TODO dialog is open", context do
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo), 1_500),
               "n was swallowed by the open menu (view: " <>
                 "#{inspect(Map.take(ViewStore.sync(), [:focus, :dialog]))})"

        assert AppReset.wait_for_no_text?("Complete / reopen"), "the menu stayed open"
        AppReset.reset!()
        {:ok, context}
      end
    end

    scenario "/ and a search with the TODO menu open" do
      given_ "the TODO menu is open", context do
        AppReset.reset!()
        open_todo_menu!()
        {:ok, context}
      end

      when_ "/ is typed, then cobalt", context do
        Keyboard.type("/")
        Process.sleep(200)
        Keyboard.type("cobalt")
        {:ok, context}
      end

      then_ "the search is cobalt", context do
        assert AppReset.wait_for_todos(&(&1.search == "cobalt"), 1_500),
               "the search is not \"cobalt\" (view: " <>
                 "#{inspect(Map.take(ViewStore.sync(), [:focus, :dialog]))})"

        assert AppReset.wait_for_no_text?("Complete / reopen"), "the menu stayed open"
        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  defp open_todo_menu! do
    Probes.click_element("icon_menu_todo")
    assert AppReset.wait_for_text?("Complete / reopen"), "the TODO menu did not open"
    Process.sleep(200)
  end
end
