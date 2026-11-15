defmodule TodoMe.InvisibleCharactersSpex do
  @moduledoc """
  Invisible format characters (a zero-width space, a word joiner, a BOM)
  neither reach a title from a paste nor hide a TODO from search.

  From QA B-449 (shift 20261019-055001): text pasted from a web page often
  carries a zero-width space. The app kept it, drew it as a box (the UI
  font has no glyph for it), and a search for the word it sat in found
  nothing: "cobalt" missed "co\\u200Bbalt". Typed with real key presses;
  the clipboard is put back afterwards.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    clipboard = ScenicWidgets.Clipboard.adapter()
    previous = clipboard.paste()

    on_exit(fn ->
      case previous do
        {:ok, text} -> clipboard.copy(text)
        _nothing -> :ok
      end
    end)

    :ok
  end

  # xclip owns the selection only after it has read all of stdin (spex 56).
  defp copy!(text) do
    clipboard = ScenicWidgets.Clipboard.adapter()
    :ok = clipboard.copy(text)

    assert Enum.any?(1..40, fn _ ->
             clipboard.paste() == {:ok, text} or (Process.sleep(50) && false)
           end),
           "the clipboard never held #{inspect(text)}"
  end

  defp visible_titles, do: Enum.map(AppReset.todos().visible, & &1.title)

  spex "Invisible characters",
    description:
      "zero-width characters pasted into a title or a search, or stored by another client",
    tags: [:clipboard, :new_todo, :search] do
    scenario "a title pasted with a zero-width space and a BOM" do
      given_ "the New TODO dialog open, \"Fix the ro\\u200Bof\\uFEFF\" on the clipboard",
             context do
        AppReset.reset_view!()
        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(500)
        copy!("Fix the ro​of﻿")
        {:ok, context}
      end

      when_ "Ctrl+V, then Z typed, then Create", context do
        Keyboard.chord(:key_v, [:ctrl])
        Process.sleep(400)
        Keyboard.type("Z")
        Process.sleep(300)
        ScenicMcp.Probes.click_element("create_todo")
        {:ok, context}
      end

      then_ "the title is stored without them, the Z after the paste", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &String.starts_with?(&1.title, "Fix the ro"))
               end),
               "no TODO from the dialog: " <> inspect(Enum.map(AppReset.todos().all, & &1.title))

        titles = Enum.map(AppReset.todos().all, & &1.title)
        assert "Fix the roofZ" in titles, "titles: #{inspect(titles)}"
        {:ok, context}
      end
    end

    scenario "a search pasted with a zero-width space" do
      given_ "the search bar focused, \"co\\u200Bbalt\" on the clipboard", context do
        AppReset.reset_view!()
        TodoStore.set_search("")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        Keyboard.type("/")
        assert AppReset.wait_for_view(fn view -> view.focus == :search end)
        copy!("co​balt")
        {:ok, context}
      end

      when_ "Ctrl+V in the search bar", context do
        Keyboard.chord(:key_v, [:ctrl])
        {:ok, context}
      end

      then_ "the search is \"cobalt\", and finds the TODO", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "cobalt" end),
               "the search is #{inspect(AppReset.todos().search)}"

        assert visible_titles() == ["Plan the cobalt expedition"],
               "listed: #{inspect(visible_titles())}"

        TodoStore.set_search("")
        {:ok, context}
      end
    end

    scenario "a zero-width space another client stored in a description" do
      given_ "Water the plants' description rewritten as \"fill the water\\u200Bcan\"",
             context do
        AppReset.reset_view!()
        TodoStore.set_search("")
        assert AppReset.wait_for_todos(fn todos -> todos.search == "" end)
        MemexSeeder.write_as_another_client!("Water the plants", "fill the water​can", [])
        {:ok, context}
      end

      when_ "\"watercan\" typed into the search bar", context do
        Keyboard.type("/")
        assert AppReset.wait_for_view(fn view -> view.focus == :search end)
        Keyboard.type("watercan")
        {:ok, context}
      end

      then_ "Water the plants is listed", context do
        assert AppReset.wait_for_todos(fn todos -> todos.search == "watercan" end),
               "the search is #{inspect(AppReset.todos().search)}"

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.map(todos.visible, & &1.title) == ["Water the plants"]
               end),
               "listed: #{inspect(visible_titles())}"

        TodoStore.set_search("")
        {:ok, context}
      end
    end
  end
end
