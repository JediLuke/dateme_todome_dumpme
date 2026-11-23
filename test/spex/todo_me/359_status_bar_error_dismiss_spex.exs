defmodule TodoMe.StatusErrorDismissSpex do
  @moduledoc """
  A write error on the status bar is "! …" with a × beside it, and a press
  on the × puts it away.

  T-98 part 2 (shell spec §2 "Status bar", §3's Error row, §7 item 6): a
  failed write's "! …" used to stay until the next successful write, and
  nothing let a person dismiss it. The error is forced the way a person
  meets one, a press refused while another program holds the memex's write
  lock (as spex 314), and the × is pressed with the mouse.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @title "Write TodoMe spex"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp todo, do: Enum.find(TodoStore.sync().all, &(&1.title == @title))

  defp error_drawn?, do: Enum.any?(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^! /))

  defp gone?(0), do: not error_drawn?()

  defp gone?(tries) do
    if error_drawn?(), do: (Process.sleep(100) && gone?(tries - 1)) || false, else: true
  end

  spex "The status bar's error has a × that dismisses it",
    description: "a refused write reads \"! …\" with a × beside it; a press on the × clears it",
    tags: [:status_bar, :complete, :memex] do
    scenario "a press refused by a busy memex, then the × pressed" do
      given_ "the fixture under All and a press refused while the memex is held", context do
        AppReset.reset!()
        TodoStore.set_filter(:all)
        assert AppReset.wait_for_todos(&(&1.filter == :all and is_nil(&1.last_error)))
        assert todo().status != "done"

        release = MemexSeeder.hold_write_lock_as_another_client!()
        AppReset.click_checkbox!(@title)
        reported? = AppReset.wait_for_todos(&is_binary(&1.last_error), 6_000)
        release.()
        assert reported?, "the refused write was never reported"
        {:ok, context}
      end

      then_ "the bar draws the error as \"! …\" and a × in the bar, right of it", context do
        assert AppReset.wait_for_text_matching?(~r/^! /),
               "no \"! …\" drawn: #{inspect(ScenicMcp.Query.rendered_text_list())}"

        assert AppReset.wait_for_on_screen?([:dismiss_error]), "no × beside the error"
        {left, top, width, height} = AppReset.element_rect!(:dismiss_error)
        {_bar_left, bar_top, _bar_w, _bar_h} = AppReset.element_rect!(:status_background)
        assert {round(width), round(height)} == {20, 20}, "the × is #{width} × #{height}"
        assert top >= bar_top, "the × at y #{top} is above the status bar (#{bar_top})"
        _ = left
        {:ok, context}
      end

      when_ "the × is pressed", context do
        AppReset.press_element!(:dismiss_error)
        {:ok, context}
      end

      then_ "the error is gone from the store and the bar, and nothing was written",
            context do
        assert AppReset.wait_for_todos(&is_nil(&1.last_error)),
               "last_error still #{inspect(TodoStore.sync().last_error)}"

        assert gone?(30),
               "still drawn: #{inspect(ScenicMcp.Query.rendered_text_list())}"

        assert todo().status != "done", "the × completed #{@title}"
        {:ok, context}
      end
    end
  end
end
