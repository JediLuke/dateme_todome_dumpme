defmodule TodoMe.TodoMenuActsOnCalendarOpenTodoSpex do
  @moduledoc """
  In Calendar view the TODO menu's rows and their keys act on the TODO open
  in the details pane (Q-109 b, Luke 2026-11-21; shell spec §2, T-94).

  Since T-74 (QA F-009) the rows were grey in the calendar even with a TODO
  open right under the menu, and `space` / `x` did nothing there. With
  nothing open they stay grey and inert: spex 332 and 203 keep that bar.

  The TODO is opened by a press on its row in the day panel, so the
  keyboard's focus stays on the hidden list, as a user's would. The menu's
  rows are pressed by their registered bounds; the checks are the stores.
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Write TodoMe spex"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  # The fixture, with @title due today so today's day panel lists it, then
  # the calendar (`c`) and a press on that row. Returns the open TODO's uuid.
  defp open_in_calendar! do
    AppReset.reset!()
    AppReset.reset_view!()
    uuid = AppReset.todo!(@title).uuid
    TodoStore.set_due_date(uuid, TodoStore.today())

    assert AppReset.wait_for_todos(
             &Enum.any?(&1.all, fn t -> t.uuid == uuid and t.meta != [] end)
           )

    Keyboard.type("c")
    assert AppReset.wait_for_view(&(&1.mode == :calendar)), "`c` did not open the calendar"
    assert AppReset.wait_for_text?(@title), "today's day panel does not list #{@title}"

    AppReset.press_element!({:cal_entry, uuid})

    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
           "the day panel's row did not open #{@title}"

    assert AppReset.view().focus == :list, "the row press moved the keyboard's focus"
    uuid
  end

  defp status(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid)).status

  defp statuses(todos), do: Map.new(todos.all, &{&1.title, &1.status})

  spex "Complete in the calendar's TODO menu",
    description: "Complete / reopen by mouse ticks the TODO open in the pane",
    tags: [:calendar, :menubar] do
    scenario "a TODO opened from today's day panel" do
      given_ "#{@title} open in the calendar's pane", context do
        uuid = open_in_calendar!()
        {:ok, Map.merge(context, %{uuid: uuid, before: AppReset.todos()})}
      end

      when_ "the one menu → Complete / reopen is pressed", context do
        open_todo_menu!()
        click_row!(:toggle_complete)
        {:ok, context}
      end

      then_ "the open TODO is done, and nothing else changed", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.uuid and &1.status == "done"))
               end),
               "Complete / reopen did not complete the open TODO (status " <>
                 "#{inspect(status(context.uuid))}): its row is still grey in the calendar"

        changed =
          statuses(AppReset.todos())
          |> Enum.reject(&(&1 in statuses(context.before)))
          |> Enum.map(&elem(&1, 0))

        assert changed == [@title], "the menu changed #{inspect(changed)}"
        assert AppReset.view().mode == :calendar
        {:ok, context}
      end
    end
  end

  spex "Space in the calendar",
    description: "space ticks the TODO open in the pane, as the menu's row does",
    tags: [:calendar, :keyboard] do
    scenario "a TODO opened from today's day panel" do
      given_ "#{@title} open in the calendar's pane", context do
        {:ok, Map.put(context, :uuid, open_in_calendar!())}
      end

      when_ "space is pressed", context do
        Keyboard.type(" ")
        {:ok, context}
      end

      then_ "the open TODO is done", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.uuid and &1.status == "done"))
               end),
               "space did not complete the open TODO (status #{inspect(status(context.uuid))})"

        {:ok, context}
      end
    end
  end

  spex "Delete in the calendar",
    description: "the menu's Delete… and `x` ask about the TODO open in the pane",
    tags: [:calendar, :menubar, :keyboard] do
    scenario "Delete… by mouse, Keep, then `x`, Keep" do
      given_ "#{@title} open in the calendar's pane", context do
        {:ok, Map.put(context, :uuid, open_in_calendar!())}
      end

      when_ "the one menu → Delete… is pressed", context do
        open_todo_menu!()
        click_row!(:delete_todo)
        {:ok, context}
      end

      then_ "the confirm asks about the open TODO", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)),
               "Delete… put up #{inspect(AppReset.view().dialog)} in the calendar"

        assert AppReset.view().selected_uuid == context.uuid
        assert AppReset.wait_for_text_matching?(~r/Write TodoMe spex/)
        {:ok, context}
      end

      when_ "Esc keeps it, and `x` is pressed", context do
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&(&1.dialog == nil)), "Esc did not close the confirm"
        Keyboard.type("x")
        {:ok, context}
      end

      then_ "`x` asks about the open TODO too, and nothing was deleted", context do
        assert AppReset.wait_for_view(&(&1.dialog == :confirm_delete)),
               "`x` put up #{inspect(AppReset.view().dialog)} in the calendar"

        assert AppReset.view().selected_uuid == context.uuid
        Keyboard.chord(:key_esc)
        assert AppReset.wait_for_view(&(&1.dialog == nil))
        TodoStore.sync()
        assert Enum.any?(AppReset.todos().all, &(&1.uuid == context.uuid)), "the TODO is gone"
        AppReset.reset!()
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end

  # The TODO rows live in the one menu behind the band's three dots (T-97).
  defp open_todo_menu! do
    AppReset.press_element!(:main_menu_button)
    Process.sleep(400)
    AppReset.element_rect!({:main_menu_row, :open_details})
  end

  defp click_row!(row) do
    AppReset.press_element!({:main_menu_row, row})
    Process.sleep(300)
    TodoStore.sync()
    ViewStore.sync()
  end
end
