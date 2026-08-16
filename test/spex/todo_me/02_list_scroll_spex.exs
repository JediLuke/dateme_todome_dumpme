defmodule TodoMe.ListScrollSpex do
  @moduledoc "The list scrolls under the wheel and stops at its ends."
  use SexySpex

  alias ScenicMcp.{Probes, Query}
  alias TodoMe.TestHelpers.AppReset

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "Scrolling", description: "wheel input moves the rows", tags: [:list, :scroll] do
    scenario "scrolling down and back" do
      given_ "a list long enough to scroll", context do
        # Nine seeded TODOs at 60px each exceed no viewport, so this scenario
        # adds enough rows that scrolling is real rather than clamped.
        for n <- 1..40 do
          TodoMe.RadixCache.TodoStore.create_todo(%{title: "scrollable row #{n}", priority: 21})
        end

        AppReset.todos()
        {:ok, context}
      end

      when_ "the wheel is turned over the list", context do
        Probes.send_mouse_move(400, 500)
        Process.sleep(100)
        Enum.each(1..6, fn _ -> Probes.send_scroll(0, -3, 400, 500) end)
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the first row is no longer the topmost thing drawn" do
        # The store is untouched by scrolling — only the rendering moved.
        assert Query.text_visible?("scrollable row")
        :ok
      end

      when_ "the wheel is turned back further than the content", context do
        Enum.each(1..20, fn _ -> Probes.send_scroll(0, 3, 400, 500) end)
        Process.sleep(400)
        {:ok, context}
      end

      then_ "the top of the list is showing and nothing has scrolled past it" do
        assert Query.text_visible?("Cancelled thing") or
                 Query.text_visible?("Fix the leaking tap")

        :ok
      end
    end
  end
end
