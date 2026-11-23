defmodule TodoMe.StatusBarQuotedTitleSpex do
  @moduledoc """
  A title with a `"` of its own is squeezed as one title: a hidden new
  TODO's "Created" message keeps its whole reason and its title is cut from
  its end (shell spec §2 "When the bar is full" item 3, §7 item 6 "Reason
  kept").

  From QA F-044 / T-159 (shift 20261123-112402): the bar found titles by
  pairing quote marks, so `12" pipe under the "big" sink` gave it four
  "titles"; it cut those to `"…"`, still overflowed, and the end cut took
  ": hidden by the search". Both cases QA reported are driven: an even
  count of inner quotes and an odd one. The search is typed and each TODO
  made through New TODO's Create; the check reads the drawn message.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @query "nothing here matches this long query about the plumbing work"
  @narrow 930
  @titles [
    ~s(Replace the 12" pipe under the "big" sink before the plumber comes on Thursday morning),
    ~s(Buy a 12" length of copper pipe and two elbow joints from the hardware shop)
  ]

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      AppReset.reset!()

      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  spex "A quoted title keeps the Created message's reason",
    description: "the title is cut from its end, the reason whole, with 1 or 2 inner quotes",
    tags: [:status_bar, :layout, :resize] do
    scenario "930 wide, a long search, two titles holding quote marks" do
      given_ "930 wide and the long search typed", context do
        AppReset.reset_view!()
        ViewportResizer.resize(@narrow, 640)
        Process.sleep(500)
        assert AppReset.wait_for_todos(&(length(&1.visible) > 1)), "the list never filled"
        AppReset.focus_field!(:search_field)
        Keyboard.type(@query)
        assert AppReset.wait_for_todos(&(&1.search == @query)), "the search was not typed"
        {:ok, context}
      end

      then_ "each quoted title, created, reads Created \"…\": hidden by the search",
            context do
        for title <- @titles do
          create!(title)
          # Posted without its reason, amended a snapshot later: wait for that.
          assert AppReset.wait_for_text_matching?(~r/^Created ".*": hidden/u),
                 "no Created message with a reason drawn"

          message = Enum.find(drawn(), &String.starts_with?(&1, "Created \""))

          assert String.ends_with?(message, "\": hidden by the search"),
                 "the reason was lost: #{inspect(message)}"

          # The cut is the title's end: what is drawn of it is its start.
          shown =
            message
            |> String.replace_prefix("Created \"", "")
            |> String.replace_suffix("\": hidden by the search", "")

          assert String.ends_with?(shown, "…"), "the title was not cut: #{inspect(message)}"
          kept = String.replace_suffix(shown, "…", "")

          assert String.starts_with?(title, kept),
                 "the title was cut in its middle: #{inspect(message)}"

          assert wait_until(fn -> not Enum.any?(drawn(), &(&1 =~ ~r/^Created/)) end, 8_000),
                 "the message never cleared"
        end

        {:ok, context}
      end
    end
  end

  defp create!(title) do
    AppReset.press_element!(:new_todo)
    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the button opened no dialog"
    assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo]), "no dialog on screen"
    Process.sleep(400)
    AppReset.focus_field!(:title_field)
    Keyboard.type(title)
    Process.sleep(300)
    Keyboard.chord(:key_enter, [:ctrl])

    assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == title end)),
           "Create stored nothing for #{inspect(title)}"
  end

  defp drawn, do: ScenicMcp.Query.rendered_text_list()

  defp wait_until(fun, ms) when ms <= 0, do: fun.()

  defp wait_until(fun, ms) do
    if fun.() do
      true
    else
      Process.sleep(100)
      wait_until(fun, ms - 100)
    end
  end
end
