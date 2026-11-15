defmodule TodoMe.SubtasksSpex do
  @moduledoc """
  Subtasks — the feature flamelex drew as a placeholder tile for four years.

  Storage is one typed link child → parent, `kind: "subtask_of"`, written
  in the child's own create (the user's "Typed link only", QA B-076);
  `meta["parent_uuid"]` is no longer written. In the list the parent has an
  `n/m` pill and a caret that shows its subtasks indented under it (U-010,
  B-165; spex 99 drives that); the details pane's Subtasks section is where
  the relationship is worked.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    :ok
  end

  spex "Subtasks",
    description: "add from the pane, stored as a subtask_of link, complete from the parent",
    tags: [:journey, :subtasks] do
    scenario "adding subtasks through the details pane" do
      when_ "a TODO is open and two subtasks typed into the pane", context do
        parent = AppReset.todo!("Plan the cobalt expedition")

        # The click resolves against the *pushed graph*, not the store: right
        # after a reseed the pane can still be drawing the previous
        # collection, and a click computed from the fresh store landed on a
        # stale row — subtasks were then typed into a deleted TODO. Wait for
        # the screen to show the row before trusting its position.
        assert AppReset.wait_for_text?(parent.title)
        Process.sleep(300)

        AppReset.click_todo!(parent.title)
        Process.sleep(700)

        # And prove the RIGHT one opened before typing into its pane.
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == parent.uuid end),
               "the click opened a different TODO than the one whose row was computed"

        AppReset.focus_point!(subtask_field_point())
        Keyboard.type("charter the boat")
        Process.sleep(300)
        Probes.send_keys("enter", [])
        Process.sleep(700)
        Keyboard.type("hire a crew")
        Process.sleep(300)
        Probes.send_keys("enter", [])
        Process.sleep(700)

        {:ok, Map.put(context, :parent, parent)}
      end

      then_ "both children exist, each linked to the parent by a subtask_of link only",
            context do
        parent = context.parent

        assert AppReset.wait_for_todos(fn todos ->
                 length(children(todos.all, parent.uuid)) == 2
               end),
               "typed two subtasks and the store holds " <>
                 inspect(children(AppReset.todos().all, parent.uuid) |> length())

        children = children(AppReset.todos().all, parent.uuid)

        assert Enum.map(children, & &1.title) |> Enum.sort() ==
                 ["charter the boat", "hire a crew"]

        # The typed link is the whole record (B-076): each child carries a
        # `subtask_of` link to the parent, and the old meta key is not written.
        for child <- children do
          assert Enum.any?(
                   child.links || [],
                   &(&1.uuid == parent.uuid and &1.kind == "subtask_of")
                 ),
                 "#{child.title} has no subtask_of link to its parent: " <>
                   inspect(child.links)

          refute Enum.any?(
                   List.wrap(child.meta),
                   &(is_map(&1) and Map.has_key?(&1, "parent_uuid"))
                 ),
                 "#{child.title} still has meta parent_uuid: " <> inspect(child.meta)
        end

        {:ok, context}
      end

      then_ "the parent wears its progress and the query bar sees the relationship",
            context do
        parent = context.parent

        assert progress(AppReset.todos().all, parent.uuid) == {0, 2}

        # has:subtasks / is:subtask through the query language, store-level:
        # the store's own search, counted as the status bar counts it.
        TodoStore.set_search("has:subtasks")

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "has:subtasks" and todos.match_count == 1 and
                   Enum.any?(todos.visible, &(&1.uuid == parent.uuid))
               end),
               "has:subtasks did not match the parent alone: " <>
                 inspect(Map.take(AppReset.todos(), [:search, :match_count]))

        TodoStore.set_search("is:subtask")

        assert AppReset.wait_for_todos(fn todos ->
                 todos.search == "is:subtask" and todos.match_count == 2
               end),
               "is:subtask did not match the two children: " <>
                 inspect(Map.take(AppReset.todos(), [:search, :match_count]))

        TodoStore.set_search("")
        assert AppReset.wait_for_todos(&(&1.search == ""))

        {:ok, context}
      end

      # INBOX U-010's "also check": the parent's Subtasks list must show a
      # new row at once, with no reopen. The press lands on whatever the pane
      # drew, so a pane still drawing one row leaves the parent open.
      then_ "the pane already draws the second row: pressing it opens that child", context do
        crew = Enum.find(AppReset.todos().all, &(&1.title == "hire a crew"))

        {x, y} = subtask_row_point(1)
        Probes.click(x + 60, y)

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == crew.uuid end),
               "the pane's second subtask row was not there to press after Enter"

        {:ok, context}
      end
    end

    scenario "completing a child from the parent's pane" do
      when_ "the first subtask's checkbox is clicked", context do
        parent = AppReset.todo!("Plan the cobalt expedition")
        [first | _rest] = children(AppReset.todos().all, parent.uuid)

        AppReset.reset_view!()
        AppReset.click_todo!(parent.title)
        Process.sleep(700)

        {x, y} = subtask_row_point(0)
        # the checkbox sits at the row's left edge
        Probes.click(x, y)
        Process.sleep(600)
        {:ok, context |> Map.put(:parent, parent) |> Map.put(:first, first)}
      end

      then_ "that child is done and the progress pill says 1 of 2", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.first.uuid))
                 todo && todo.status == "done"
               end),
               "the pane's subtask checkbox did not complete the child"

        assert progress(AppReset.todos().all, context.parent.uuid) == {1, 2}
        {:ok, context}
      end

      then_ "clicking the other child's title opens it", context do
        # Rows are in the order the children were added (QA B-053); the
        # collection's own order puts the one just ticked last.
        open_child =
          AppReset.todos().all
          |> children(context.parent.uuid)
          |> Enum.find(&(&1.status != "done"))

        {x, y} = subtask_row_point(1)
        # the title strip starts 20px right of the checkbox
        Probes.click(x + 60, y)
        Process.sleep(600)

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == open_child.uuid end),
               "clicking a subtask row did not open it"

        # And the child knows where it belongs: the store's parent read, which
        # the list's tree and the pane's "↳ parent" line both rely on.
        assert parent_uuid(Enum.find(AppReset.todos().all, &(&1.uuid == open_child.uuid))) ==
                 context.parent.uuid

        {:ok, context}
      end
    end

    # Q-015's last half, applied shift 20261014-040001: the field was blank,
    # with nothing saying what it is for.
    scenario "the empty subtask field says what it is for" do
      when_ "a TODO is open", context do
        AppReset.reset!()
        todo = AppReset.todo!("Write TodoMe spex")
        assert AppReset.wait_for_text?(todo.title)
        Process.sleep(300)
        AppReset.click_todo!(todo.title)

        assert AppReset.wait_for_view(&(&1.selected_uuid == todo.uuid)),
               "clicking the row did not open it"

        {:ok, context}
      end

      then_ "its subtask field reads \"+ add a subtask…\"", context do
        assert AppReset.wait_for_on_screen?([:subtask_field]),
               "the subtask field is not on screen"

        assert AppReset.wait_for_text?("+ add a subtask…"), "the empty subtask field has no hint"
        {:ok, context}
      end

      when_ "a letter is typed into it", context do
        AppReset.focus_point!(subtask_field_point())
        Keyboard.type("c")
        {:ok, context}
      end

      then_ "the hint is gone", context do
        assert AppReset.wait_for_no_text?("+ add a subtask…"), "the hint stayed over typed text"
        {:ok, context}
      end
    end
  end

  # The spex boundary can't see `TodoMe.Core` (QA B-003), so the relationship
  # is read off the snapshot as storage holds it: a child's `subtask_of` link.
  defp parent_uuid(todo) do
    Enum.find_value(todo.links || [], fn link ->
      is_map(link) and to_string(Map.get(link, :kind)) == "subtask_of" and link.uuid
    end)
  end

  defp children(all, parent_uuid), do: Enum.filter(all, &(parent_uuid(&1) == parent_uuid))

  # The parent's pill: done of open-or-done children (a cancelled one is no
  # work left, Q-029; none is cancelled here).
  defp progress(all, parent_uuid) do
    kids = Enum.reject(children(all, parent_uuid), &(&1.status == "cancelled"))
    {Enum.count(kids, &(&1.status == "done")), length(kids)}
  end

  # The Nth subtask row's checkbox centre, from the pane's layout tables:
  # the details pane is the right half of the content area, the section top
  # is `pane_height - 330`, rows are 26px, the check rect is 14px at the
  # section's left pad. Tuple ids ({:subtask_check, uuid}) cannot go through
  # `click_element` — its lookup table holds atoms only (documented
  # scenic_mcp limitation), so geometry it is.
  # The field's registered origin, normalised: the semantic table reports
  # details-pane children in PANE-LOCAL coordinates under some orderings and
  # in screen coordinates under others (upstream scenic_mcp inconsistency).
  # The pane is the right half of the content area, so the two spellings are
  # distinguishable by which side of the midline x falls on — and viewport
  # arithmetic alone is not trustworthy either, since the WM's granted height
  # can differ from what the layout used.
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 16}
  end

  defp subtask_row_point(index) do
    {:ok, %Scenic.ViewPort{size: {w, h}}} = Scenic.ViewPort.info(:main_viewport)
    pane_left = w / 2
    pane_height = h - 108 - 26
    top = pane_height - 330 + 10

    {pane_left + 24 + 7, 108 + top + index * 26 + 13}
  end
end
