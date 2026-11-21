defmodule TodoMe.SearchPutScrollsToCaretSpex do
  @moduledoc """
  When the app rewrites the search field's text (a pick from the popup, the
  × clear), the field scrolls to its caret, as it does while typing.

  From QA B-250: in an 800 px window the search field is about 110 px wide.
  Picking `status:blocked` left it showing "status:bloc" with the caret and
  the rest out of view until the next key; the × clear after a long query
  left the empty field scrolled, its caret off the left edge.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  # The popup sits 2 px under the bar (10..42 since T-95 part 2); its rows are 26 px.
  @first_row_y 44 + 15

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  spex "A rewritten search field shows its caret",
    description: "a put scrolls the narrow field the way typing does",
    tags: [:search, :resize] do
    scenario "a pick, then the × clear, in an 800 px window" do
      given_ "an 800 x 500 window with status: typed into the bar", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewportResizer.resize(800, 500)
        Process.sleep(800)
        AppReset.focus_field!(:search_field)
        Keyboard.type("status:")
        assert AppReset.wait_for_todos(&(&1.search == "status:"))
        Process.sleep(400)

        assert offset_x(:search_field) == 0,
               "status: alone already scrolled the field " <>
                 "(#{inspect(offset_x(:search_field))} px)"

        {:ok, context}
      end

      when_ "blocked is picked from the popup", context do
        # untriaged, in_progress, blocked: the third value row.
        Probes.click(60, @first_row_y + 2 * 26)

        assert AppReset.wait_for_todos(&(&1.search == "status:blocked ")),
               "clicking status:blocked did not complete the token " <>
                 "(search = #{inspect(AppReset.todos().search)})"

        {:ok, context}
      end

      then_ "the field scrolls to the caret after the picked token", context do
        assert poll(fn -> offset_x(:search_field) > 0 end),
               "the field still shows the query's start: its caret, after " <>
                 "\"status:blocked \", is off its right edge"

        {:ok, context}
      end

      when_ "more is typed, then the × clears the search", context do
        Keyboard.type("abc")
        assert AppReset.wait_for_todos(&(&1.search == "status:blocked abc"))
        Process.sleep(300)
        AppReset.click_element_at!(:clear_search)
        assert AppReset.wait_for_todos(&(&1.search == "")), "the × did not clear the search"
        {:ok, context}
      end

      then_ "the empty field shows its start, where its caret is", context do
        assert poll(fn -> offset_x(:search_field) == 0 end),
               "the empty search field is still scrolled " <>
                 "#{inspect(offset_x(:search_field))} px: its caret is off its left edge"

        ViewportResizer.resize(1680, 1005)
        Process.sleep(500)
        AppReset.reset!()
        {:ok, context}
      end
    end
  end

  # As spex 143: a field's horizontal scroll, read from its process. Only
  # scene processes are asked: a `:sys` call to every process timed out.
  defp offset_x(id) do
    Process.list()
    |> Enum.filter(&scene?/1)
    |> Enum.find_value(fn pid ->
      try do
        case :sys.get_state(pid, 500) do
          %{assigns: %{state: %{id: ^id, scroll: %{offset_x: x}}}} -> x
          _ -> nil
        end
      catch
        _, _ -> nil
      end
    end)
  end

  defp scene?(pid) do
    case Process.info(pid, :dictionary) do
      {:dictionary, dict} -> Keyword.get(dict, :"$initial_call") == {Scenic.Scene, :init, 1}
      nil -> false
    end
  end

  defp poll(fun, tries \\ 20) do
    cond do
      fun.() -> true
      tries == 0 -> false
      true -> Process.sleep(100) && poll(fun, tries - 1)
    end
  end
end
