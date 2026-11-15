defmodule TodoMe.TreeKeysSpex do
  @moduledoc """
  The list's tree from the keyboard: → opens the parent under the cursor,
  ← shuts it, or climbs from a subtask to its parent, and `j` steps over a
  shut parent's subtasks.

  From QA B-165 piece 4 (INBOX U-010): "→ expands, ← collapses or goes to
  the parent".
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Plan the cobalt expedition"
  # Added in this order, which is also A-Z: subtasks follow the sort
  # (Q-041), and `AppReset.reset_view!` leaves Title A-Z.
  @first "Hire a cobalt guide"
  @second "Pack the cobalt crates"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "Tree keys",
    description: "→ opens, ← shuts or climbs, j skips shut subtasks",
    tags: [:subtasks, :list, :keyboard] do
    scenario "open, climb, shut and step over a parent from the keyboard" do
      given_ "a shut parent with two subtasks, the cursor on it", context do
        AppReset.reset!()
        AppReset.reset_view!()
        parent = AppReset.todo!(@parent)
        # Setup, not the gesture under test: spex 29 drives the subtask field
        # and spex 99 the caret.
        TodoStore.add_subtask(parent.uuid, @first)
        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @first end))
        TodoStore.add_subtask(parent.uuid, @second)
        assert AppReset.wait_for_todos(&(@second in titles(&1)))
        TodoStore.set_expanded(parent.uuid, false)
        assert AppReset.wait_for_todos(&(@first not in titles(&1)))

        Keyboard.chord(:key_home)
        walk_to!(parent.uuid)
        {:ok, Map.put(context, :parent, parent)}
      end

      when_ "→ is pressed", context do
        Keyboard.chord(:key_right)
        {:ok, context}
      end

      then_ "the subtasks are drawn under it, and the cursor stays on it", context do
        assert AppReset.wait_for_todos(fn snap ->
                 after_parent(titles(snap), 2) == [@first, @second]
               end),
               "→ did not show the subtasks: #{inspect(titles(AppReset.todos()))}"

        assert AppReset.todos().cursor == context.parent.uuid
        {:ok, context}
      end

      when_ "j steps onto the first subtask, then ← is pressed", context do
        first = AppReset.todo!(@first)
        Keyboard.chord(:key_j)

        assert AppReset.wait_for_todos(&(&1.cursor == first.uuid)),
               "j did not step onto the first subtask"

        Keyboard.chord(:key_left)
        {:ok, context}
      end

      then_ "the cursor climbs to the parent, which stays open", context do
        assert AppReset.wait_for_todos(&(&1.cursor == context.parent.uuid)),
               "← on a subtask did not climb to its parent"

        assert @first in titles(AppReset.todos())
        {:ok, context}
      end

      when_ "← is pressed again, then j", context do
        Keyboard.chord(:key_left)

        assert AppReset.wait_for_todos(&(@first not in titles(&1))),
               "← on an open parent did not shut it: #{inspect(titles(AppReset.todos()))}"

        Keyboard.chord(:key_j)
        {:ok, context}
      end

      then_ "j steps over the hidden subtasks to the next top-level row", context do
        expected = AppReset.todos() |> titles() |> after_parent(1)

        assert AppReset.wait_for_todos(fn snap ->
                 snap.cursor != context.parent.uuid and
                   Enum.find(snap.visible, &(&1.uuid == snap.cursor)).title in expected
               end),
               "j did not land on the row after the shut parent"

        refute AppReset.todos().cursor in Enum.map(
                 Enum.filter(AppReset.todos().all, &(&1.title in [@first, @second])),
                 & &1.uuid
               )

        {:ok, context}
      end
    end
  end

  # `j` until the cursor is on `uuid`: the fixture is nine rows.
  defp walk_to!(uuid, tries \\ 12)
  defp walk_to!(_uuid, 0), do: flunk("j never reached the parent")

  defp walk_to!(uuid, tries) do
    if AppReset.wait_for_todos(&(&1.cursor == uuid), 400) do
      :ok
    else
      Keyboard.chord(:key_j)
      walk_to!(uuid, tries - 1)
    end
  end

  defp titles(snap), do: Enum.map(snap.visible, & &1.title)

  defp after_parent(titles, n) do
    case Enum.find_index(titles, &(&1 == @parent)) do
      nil -> []
      at -> Enum.slice(titles, at + 1, n)
    end
  end
end
