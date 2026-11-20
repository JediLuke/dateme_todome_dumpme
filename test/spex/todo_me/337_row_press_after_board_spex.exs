defmodule TodoMe.RowPressAfterBoardSpex do
  @moduledoc """
  A list row pressed by its title opens it after a trip to the board.

  The spex press a row by its card's semantic id, `{:todo_card, uuid}`
  (`AppReset.click_todo!/1`, T-4). The board draws its cards under the same
  ids, and once the board has been shown its entries stay in the semantic
  table after Tab brings the list back, under a scene with no transform. The
  helper must press the list's card, not complain that the id is drawn twice
  or press where the board's card was. Spex 243 met this only when the board
  had been shown earlier in the same run; this one shows it on purpose
  (T-4 part 2, the reviewer's nit 5 on part 1).
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  spex "A row pressed by title after the board", tags: [:list, :kanban, :row] do
    scenario "Tab to the board, Tab back, press a row by its title" do
      given_ "the list, nothing open, and the board shown once", context do
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        target = AppReset.todos().visible |> Enum.at(2)
        assert target, "the fixture shows fewer than three TODOs"

        Keyboard.chord(:key_tab)
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        Process.sleep(800)

        Keyboard.chord(:key_tab)
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        Process.sleep(800)

        {:ok, Map.put(context, :target, target)}
      end

      when_ "the row is pressed by its title", context do
        AppReset.click_todo!(context.target.title)
        {:ok, context}
      end

      then_ "the details pane shows that TODO", context do
        assert AppReset.wait_for_view(fn view ->
                 view.selected_uuid == context.target.uuid
               end),
               "the press opened #{inspect(AppReset.view().selected_uuid)}, not " <>
                 inspect(context.target.title)

        {:ok, context}
      end
    end
  end
end
