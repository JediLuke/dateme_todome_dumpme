defmodule TodoMe.ShutPaneUnseenCursorSpex do
  @moduledoc """
  A search that hides the open TODO keeps the cursor on it (Q-027). Once the
  pane is shut, nothing on screen shows that TODO, so the list's keys act on
  nothing until `j`/`k` step onto a drawn row.

  From QA B-425 (shift 20261018-204001; B-356's lead): with "Water the
  plants" open, a search for "tap" and the pane's ×, no row was highlighted
  but space completed Water, `>` stepped its status, Enter opened it again,
  `x` asked to delete it and `e` opened its editor, all unseen in the list;
  the hints still offered "enter open   space done".
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @open "Water the plants"
  @plain ~r/^j\/k move\s+enter open\s+space done\s+n new\s+\/ search$/
  @unseen ~r/^j\/k move\s+n new\s+\/ search$/

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp statuses(snap), do: Map.new(snap.all, &{&1.uuid, &1.status})
  defp highlighted?(snap), do: Enum.any?(snap.visible, &(&1.uuid == snap.cursor))

  spex "The list's keys after the pane shuts on a TODO a search hid",
    description: "act on nothing unseen; j steps onto a drawn row, which then acts",
    tags: [:list, :details, :search, :keyboard, :cursor, :hints] do
    scenario "× on the open TODO a search hides, then the list's keys" do
      given_ "\"#{@open}\" open, a search for tap, the pane shut by its ×", context do
        AppReset.reset!()
        TodoStore.set_filter(:all)
        assert AppReset.wait_for_todos(&(&1.filter == :all))
        uuid = AppReset.todo!(@open).uuid
        AppReset.click_todo!(@open)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))

        AppReset.focus_field!(:search_field)
        Process.sleep(200)
        Keyboard.type("tap")
        assert AppReset.wait_for_todos(&(&1.search == "tap" and &1.cursor == uuid))
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&(&1.focus == :list and &1.selected_uuid == uuid))

        AppReset.click_element_at!(:close_details)

        assert AppReset.wait_for_view(&(&1.selected_uuid == nil and &1.focus == :list)),
               "the pane's × did not shut it"

        snap = TodoStore.sync()
        assert snap.visible != [], "the search for tap shows no row"

        if highlighted?(snap),
          do: flunk("the search for tap still draws #{inspect(@open)}: nothing is hidden")

        {:ok, Map.merge(context, %{uuid: uuid, before: statuses(snap)})}
      end

      then_ "the hints offer only j/k, n and /", context do
        assert AppReset.wait_for_text_matching?(@unseen),
               "hints drawn: " <>
                 inspect(Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/j\/k/)))

        {:ok, context}
      end

      when_ "space, >, Enter, x and e are pressed", context do
        for {key, how} <- [
              {" ", :type},
              {">", :type},
              {:key_enter, :chord},
              {"x", :type},
              {"e", :type}
            ] do
          if how == :type, do: Keyboard.type(key), else: Keyboard.chord(key)

          if AppReset.wait_for_todos(&(statuses(&1) != context.before), 600) do
            snap = TodoStore.sync()

            changed =
              for %{uuid: uuid, status: status} = todo <- snap.all,
                  status != context.before[uuid],
                  do: {todo.title, status}

            flunk("#{inspect(key)} changed #{inspect(changed)}, unseen in the list")
          end

          view = ViewStore.sync()

          if view.selected_uuid != nil or view.dialog != nil or view.editing? do
            flunk(
              "#{inspect(key)} acted on the TODO the list doesn't draw: pane " <>
                "#{inspect(view.selected_uuid)}, dialog #{inspect(view.dialog)}, " <>
                "editing #{inspect(view.editing?)}"
            )
          end
        end

        {:ok, context}
      end

      then_ "j steps onto a drawn row, with the usual hints", context do
        Keyboard.type("j")

        assert AppReset.wait_for_todos(&highlighted?/1),
               "j left no row highlighted (cursor #{inspect(TodoStore.sync().cursor)})"

        assert AppReset.wait_for_text_matching?(@plain),
               "the usual hints are not back over a highlighted row"

        {:ok, Map.put(context, :row, TodoStore.sync().cursor)}
      end

      then_ "space then completes the highlighted row", context do
        Keyboard.type(" ")

        assert AppReset.wait_for_todos(fn snap ->
                 Enum.any?(snap.all, &(&1.uuid == context.row and &1.status == "done"))
               end),
               "space on the highlighted row completed nothing"

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
