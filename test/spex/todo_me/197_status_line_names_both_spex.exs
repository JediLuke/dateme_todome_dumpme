defmodule TodoMe.StatusLineNamesBothSpex do
  @moduledoc """
  A status line too long for a narrow window shortens its longest quoted
  title, not its end, so a line naming two TODOs still names both.

  From QA B-298 (shift 20261016-222001): at 800×500, dragging a TODO with a
  70-character title onto "Plan the cobalt expedition" said
  `Moved "Call the council … Elm Road" under "Plan…`: the moved title was
  drawn whole and the parent it went under was cut to four letters.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder, ViewportResizer}

  @long "Call the council about the broken streetlight on the corner of Elm Road"
  @renamed "Old idea"
  @parent "Fix the leaking tap"
  @x 300

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  # The screen y of the row drawing `title`, as spex 106.
  defp row_y(title) do
    uuid = AppReset.todo!(title).uuid
    index = Enum.find_index(AppReset.todos().rows, &(&1.uuid == uuid and not &1.loop?))
    assert index, "#{inspect(title)} is not drawn as a row"
    assert index < 6, "#{inspect(title)} is row #{index}, below an 800×500 list"
    {_x, y} = AppReset.row_point(index)
    y
  end

  defp drag!(from_title, onto_title) do
    from_y = row_y(from_title)
    to_y = row_y(onto_title)
    Probes.send_mouse_move(@x, from_y)
    Process.sleep(80)
    Probes.mouse_down(@x, from_y)
    Process.sleep(80)

    Enum.each(1..10, fn i ->
      Probes.send_mouse_move(@x, from_y + (to_y - from_y) * i / 10)
      Process.sleep(20)
    end)

    Process.sleep(300)
    Probes.mouse_up(@x, to_y)
    Process.sleep(400)
  end

  defp parent_uuid(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(Map.get(link, :kind)) == "subtask_of", do: Map.get(link, :uuid)
    end)
  end

  defp drawn_line(prefix),
    do: Enum.find(ScenicMcp.Query.rendered_text_list(), &String.starts_with?(&1, prefix))

  spex "The status line names both TODOs",
    description: "a long line shortens its longest title, not its end",
    tags: [:layout, :subtasks, :list] do
    scenario "a long-titled TODO dragged under another in an 800×500 window" do
      given_ "a TODO with a 70-character title, in an 800×500 window", context do
        AppReset.reset!()
        AppReset.reset_view!()
        MemexSeeder.rename_as_another_client!(@renamed, @long)
        assert AppReset.wait_for_todos(fn t -> Enum.any?(t.all, &(&1.title == @long)) end)
        ViewportResizer.resize(800, 500)
        Process.sleep(800)
        assert AppReset.wait_for_text?(@parent)
        {:ok, context}
      end

      when_ "its row is dragged onto #{inspect(@parent)}", context do
        drag!(@long, @parent)
        parent = AppReset.todo!(@parent)

        assert AppReset.wait_for_todos(fn t ->
                 Enum.any?(t.all, &(&1.title == @long and parent_uuid(&1) == parent.uuid))
               end),
               "the drop did not move the TODO under #{inspect(@parent)}"

        {:ok, context}
      end

      then_ "the line names the parent whole and shortens the long title", context do
        count = "#{length(AppReset.todos().visible)} of #{length(AppReset.todos().all)} TODOs"
        assert AppReset.wait_for_text?(count), "no #{inspect(count)} on the status line"

        drawn = drawn_line("Moved")
        assert drawn, "no Moved line on the status bar"

        assert String.ends_with?(drawn, ~s(under "#{@parent}")),
               "the parent is not named whole: #{inspect(drawn)}"

        assert drawn =~ "…", "nothing was shortened: #{inspect(drawn)}"
        assert String.starts_with?(drawn, ~s(Moved "Call the council)), inspect(drawn)
        {:ok, context}
      end
    end
  end
end
