defmodule TodoMe.CaretKeepsTypingSpex do
  @moduledoc """
  A list caret opens or shuts its parent and nothing else, and a list
  checkbox completes its row and nothing else: the field being typed in
  keeps the keyboard.

  From QA B-181 (shift 20261015-022001): a caret press blurred the details
  editor's title, so the next letters went nowhere and Ctrl+S did nothing;
  with a half-typed subtask the keyboard went back to the list, so the `x`
  of the next word asked to delete the open TODO. A refused row press
  already handed the keyboard back (QA B-168); a caret press didn't.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @parent "Plan the cobalt expedition"
  @child "Pack the cobalt crates"
  @edited "Water the plants"
  # The caret's slot, as spex 99 has it, and the checkbox's (B-182).
  @caret_x 41
  @check_x 16
  @ticked "Write TodoMe spex"
  @board_edited "Old idea"
  # The menubar and tools bar above the main pane, as spex 22 has them.
  @chrome_top 52

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "a caret press keeps the keyboard",
    description: "the editor and the subtask field type on after a caret press",
    tags: [:subtasks, :list, :edit, :focus] do
    scenario "a caret pressed mid-edit, then typing and Ctrl+S" do
      given_ "a parent with a subtask, and another TODO's title being edited", context do
        parent = seed_parent!()
        todo = AppReset.todo!(@edited)
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(600)
        Keyboard.chord(:key_end)
        Keyboard.type(" XYZ")
        Process.sleep(300)
        {:ok, Map.merge(context, %{uuid: todo.uuid, parent: parent})}
      end

      when_ "the parent's caret is pressed", context do
        before = caret(AppReset.todos(), context.parent.uuid)
        press_caret!(@parent)
        Process.sleep(600)
        {:ok, Map.put(context, :before, before)}
      end

      then_ "the parent turned over and the editor is still open", context do
        assert AppReset.wait_for_todos(&(caret(&1, context.parent.uuid) != context.before)),
               "the caret press missed"

        assert AppReset.view().editing?
        assert AppReset.view().selected_uuid == context.uuid
        {:ok, context}
      end

      when_ "typing goes on and Ctrl+S is pressed", context do
        Keyboard.type(" Q")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "storage holds the whole edit", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.find(todos.all, &(&1.uuid == context.uuid)).title == @edited <> " XYZ Q"
               end),
               "title: #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title)}, " <>
                 "editing?: #{AppReset.view().editing?}"

        {:ok, context}
      end
    end

    scenario "a caret pressed with a subtask half typed, then typing and Enter" do
      given_ "a parent with a subtask, and another TODO's subtask field holding a draft",
             context do
        parent = seed_parent!()
        todo = AppReset.todo!(@edited)
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)
        AppReset.focus_point!(subtask_field_point())
        Process.sleep(300)
        Keyboard.type("buy")
        Process.sleep(300)
        {:ok, Map.merge(context, %{uuid: todo.uuid, parent: parent})}
      end

      when_ "the parent's caret is pressed, and typing goes on with an x", context do
        before = caret(AppReset.todos(), context.parent.uuid)
        press_caret!(@parent)
        Process.sleep(600)

        assert AppReset.wait_for_todos(&(caret(&1, context.parent.uuid) != before)),
               "the caret press missed"

        Keyboard.type(" wax")
        Process.sleep(300)
        Keyboard.chord(:key_enter)
        {:ok, context}
      end

      then_ "the subtask is filed whole, and nothing asked to delete", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == "buy wax"))
               end),
               "no \"buy wax\" subtask; dialog: #{inspect(Map.get(AppReset.view(), :dialog))}"

        assert Map.get(AppReset.view(), :dialog) == nil
        assert Enum.any?(AppReset.todos().all, &(&1.uuid == context.uuid))
        {:ok, context}
      end
    end

    # QA B-182: the checkbox is the caret's sibling, and blurred the editor
    # the same way.
    scenario "another row's checkbox ticked mid-edit, then typing and Ctrl+S" do
      given_ "a TODO's title being edited", context do
        AppReset.reset!()
        AppReset.reset_view!()
        todo = AppReset.todo!(@edited)
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(600)
        Keyboard.chord(:key_end)
        Keyboard.type(" XYZ")
        Process.sleep(300)
        {:ok, Map.merge(context, %{uuid: todo.uuid, ticked: AppReset.todo!(@ticked)})}
      end

      when_ "another row's checkbox is pressed", context do
        {x, y} = AppReset.row_point!(context.ticked.title, @check_x)
        Probes.click(x, y)
        {:ok, context}
      end

      then_ "that row is done and the editor is still open", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.find(todos.all, &(&1.uuid == context.ticked.uuid)).status == "done"
               end),
               "the checkbox press missed"

        Process.sleep(400)
        assert AppReset.view().editing?
        assert AppReset.view().selected_uuid == context.uuid
        {:ok, context}
      end

      when_ "typing goes on and Ctrl+S is pressed", context do
        Keyboard.type(" Q")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "storage holds the whole edit", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.find(todos.all, &(&1.uuid == context.uuid)).title == @edited <> " XYZ Q"
               end),
               "title: #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title)}, " <>
                 "editing?: #{AppReset.view().editing?}"

        {:ok, context}
      end
    end

    # QA B-182 on the board: its checkbox blurred the editor the same way.
    scenario "a board card's checkbox ticked mid-edit, then typing and Ctrl+S" do
      given_ "the board, and a card's TODO being edited", context do
        AppReset.reset!()
        AppReset.reset_view!()
        # Setup, not the gesture under test: spex 10 drives the View switch.
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        Process.sleep(600)
        todo = AppReset.todo!(@board_edited)
        Probes.click(column_width() / 2, @chrome_top + card_top!(todo.uuid) + 32)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(600)
        Keyboard.chord(:key_end)
        Keyboard.type(" AB")
        Process.sleep(300)
        {:ok, Map.merge(context, %{uuid: todo.uuid, ticked: AppReset.todo!(@ticked)})}
      end

      when_ "another untriaged card's checkbox is pressed", context do
        # Both cards are untriaged: the first column, whose checkbox sits at
        # x 12-28, level with the card's middle.
        Probes.click(20, @chrome_top + card_top!(context.ticked.uuid) + 32)
        {:ok, context}
      end

      then_ "that card is done and the editor is still open", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.find(todos.all, &(&1.uuid == context.ticked.uuid)).status == "done"
               end),
               "the checkbox press missed"

        Process.sleep(400)
        assert AppReset.view().editing?
        assert AppReset.view().selected_uuid == context.uuid
        {:ok, context}
      end

      when_ "typing goes on and Ctrl+S is pressed", context do
        Keyboard.type(" C")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "storage holds the whole edit", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.find(todos.all, &(&1.uuid == context.uuid)).title ==
                   @board_edited <> " AB C"
               end),
               "title: #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title)}, " <>
                 "editing?: #{AppReset.view().editing?}"

        ViewStore.show_list()
        {:ok, context}
      end
    end

    # QA B-183: a press on the list's scrollbar opens nothing either, and
    # blurred the editor the same way.
    scenario "the list's scrollbar track pressed mid-edit, then typing and Ctrl+S" do
      given_ "a list long enough to scroll, and its first TODO's title being edited",
             context do
        # Setup, not the gesture under test: spex 25 drives the scrollbar.
        MemexSeeder.reset_with_bulk!(40)
        AppReset.reset_view!()
        todo = hd(AppReset.todos().visible)
        {x, y} = AppReset.row_point(0)
        Probes.click(x, y)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(600)
        Keyboard.chord(:key_end)
        Keyboard.type(" AB")
        Process.sleep(300)
        {:ok, Map.merge(context, %{uuid: todo.uuid, title: todo.title})}
      end

      when_ "the scrollbar's track is pressed near its foot", context do
        {:ok, %Scenic.ViewPort{size: {w, h}}} = Scenic.ViewPort.info(:main_viewport)
        # The list is the left half while the pane is open; its 12px lane
        # is at the right edge, the thumb at the top.
        {:ok, Map.put(context, :track, {w / 2 - 8, h - 60})}
        |> tap(fn {:ok, %{track: {x, y}}} -> Probes.click(x, y) end)
      end

      then_ "the editor is still open", context do
        Process.sleep(600)
        assert AppReset.view().editing?
        assert AppReset.view().selected_uuid == context.uuid
        {:ok, context}
      end

      when_ "typing goes on and Ctrl+S is pressed", context do
        Keyboard.type(" C")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "storage holds the whole edit", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.find(todos.all, &(&1.uuid == context.uuid)).title ==
                   context.title <> " AB C"
               end),
               "title: #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title)}, " <>
                 "editing?: #{AppReset.view().editing?}"

        # The press really was the track's: the list paged away from row 1.
        # (`row_owner_at` closes the pane, so only once the edit is saved.)
        owner = AppReset.row_owner_at({200, 150})
        assert owner && owner != context.uuid, "the track press did not scroll the list"

        AppReset.reset!()
        {:ok, context}
      end
    end

    # QA B-184: the bare list below the last row held nothing that heard a
    # press, so only the editor's field did, and it gave the keyboard up.
    scenario "the empty list below the rows pressed mid-edit, then typing and Ctrl+S" do
      given_ "the fixture, and a TODO's title being edited", context do
        AppReset.reset!()
        AppReset.reset_view!()
        todo = AppReset.todo!(@edited)
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(600)
        Keyboard.chord(:key_end)
        Keyboard.type(" AB")
        Process.sleep(300)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "the list is pressed well below its last row", context do
        {:ok, %Scenic.ViewPort{size: {_w, h}}} = Scenic.ViewPort.info(:main_viewport)
        {_x, last_y} = AppReset.row_point(length(AppReset.todos().visible) - 1)
        blank = {200, h - 80}
        assert elem(blank, 1) > last_y + 60, "the press would land on a row"
        Probes.click(elem(blank, 0), elem(blank, 1))
        Process.sleep(600)
        {:ok, context}
      end

      then_ "the editor is still open on the same TODO", context do
        assert AppReset.view().editing?
        assert AppReset.view().selected_uuid == context.uuid
        {:ok, context}
      end

      when_ "typing goes on and Ctrl+S is pressed", context do
        Keyboard.type(" C")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "storage holds the whole edit", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.find(todos.all, &(&1.uuid == context.uuid)).title == @edited <> " AB C"
               end),
               "title: #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title)}, " <>
                 "editing?: #{AppReset.view().editing?}"

        ViewStore.show_list()
        {:ok, context}
      end
    end

    # QA B-186: shutting a parent hid the subtask under the highlight, and
    # the highlight fell to the next row after it, a TODO nobody aimed at.
    scenario "a caret shut over its own subtask's highlight" do
      given_ "an open parent, and the highlight on its subtask", context do
        parent = seed_parent!()
        child = AppReset.todo!(@child)
        AppReset.click_todo!(@child)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == child.uuid end)
        Process.sleep(400)
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == nil end)
        assert AppReset.todos().cursor == child.uuid
        Process.sleep(300)
        {:ok, Map.merge(context, %{parent: parent, child: child})}
      end

      when_ "the parent's caret is pressed", context do
        press_caret!(@parent)
        {:ok, context}
      end

      then_ "the parent is shut and the highlight is on it", context do
        assert AppReset.wait_for_todos(&(caret(&1, context.parent.uuid) == :collapsed)),
               "the caret press missed"

        assert AppReset.wait_for_todos(&(&1.cursor == context.parent.uuid)),
               "cursor on #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == AppReset.todos().cursor)).title)}"

        {:ok, context}
      end
    end

    # QA B-185: the status bar, the tools bar's bare stretch and the title
    # band did the same.
    scenario "the status bar, the tools bar's blank end and the title band pressed mid-edit" do
      given_ "the fixture, and a TODO's title being edited", context do
        AppReset.reset!()
        AppReset.reset_view!()
        todo = AppReset.todo!(@edited)
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(600)
        Keyboard.chord(:key_end)
        Keyboard.type(" AB")
        Process.sleep(300)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "the status bar is pressed, typing goes on, then the tools bar's far end, then the band's top corner",
            context do
        {:ok, %Scenic.ViewPort{size: {w, h}}} = Scenic.ViewPort.info(:main_viewport)
        Probes.click(200, h - 12)
        Process.sleep(600)
        Keyboard.type(" C")
        Process.sleep(300)
        # The band's bare stretch between the view switch and + New TODO:
        # nothing but the band's background is drawn there. Found from the
        # controls' bounds, since T-97 2b-2c put + New TODO where a fixed
        # w - 100 used to be bare.
        {bare_x, bare_y} = bare_band_point!()
        Probes.click(bare_x, bare_y)
        Process.sleep(600)
        Keyboard.type(" D")
        Process.sleep(300)
        # The band's top-right corner, above the menubar's row: bare chrome
        # (where the title band's bare background was before T-95 part 2).
        Probes.click(w - 40, 4)
        Process.sleep(600)
        Keyboard.type(" E")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])
        {:ok, context}
      end

      then_ "storage holds the whole edit", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.find(todos.all, &(&1.uuid == context.uuid)).title == @edited <> " AB C D E"
               end),
               "title: #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title)}, " <>
                 "editing?: #{AppReset.view().editing?}"

        ViewStore.show_list()
        {:ok, context}
      end
    end
  end

  defp seed_parent! do
    AppReset.reset!()
    AppReset.reset_view!()
    parent = AppReset.todo!(@parent)
    # Setup, not the gesture under test: spex 29 drives the subtask field.
    TodoStore.add_subtask(parent.uuid, @child)
    assert AppReset.wait_for_todos(&Enum.any?(&1.visible, fn t -> t.title == @child end))
    assert AppReset.wait_for_text?(@child)
    Process.sleep(300)
    parent
  end

  defp caret(snap, uuid), do: Enum.find(snap.rows, &(&1.uuid == uuid)).caret

  defp press_caret!(title) do
    {x, y} = AppReset.row_point!(title, @caret_x)
    Probes.click(x, y)
  end

  # As spex 45: the field's origin may come back in the pane's coordinates.
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + @chrome_top}, else: {x, y}
    {sx + 120, sy + 16}
  end

  defp column_width do
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)
    w / 5
  end

  # As spex 22: a card's rect carries `{:todo_card, uuid}`, its top edge in
  # the board's own coordinates.
  defp card_top!(uuid) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        id = Map.get(e, "raw_id") || Map.get(e, :raw_id)
        id == {:todo_card, uuid} or id == inspect({:todo_card, uuid})
      end) || raise "no card with uuid #{uuid} in the semantic table"

    bounds = Map.get(element, "bounds") || Map.get(element, :bounds)
    Map.get(bounds, "top") || Map.get(bounds, :top)
  end

  # Halfway between the view switch's right edge and + New TODO's left
  # edge, at the band's middle.
  defp bare_band_point! do
    {seg_left, seg_top, seg_width, seg_height} = AppReset.element_rect!(:view_seg_calendar)
    {new_left, _top, _width, _height} = AppReset.element_rect!(:new_todo)
    {(seg_left + seg_width + new_left) / 2, seg_top + seg_height / 2}
  end
end
