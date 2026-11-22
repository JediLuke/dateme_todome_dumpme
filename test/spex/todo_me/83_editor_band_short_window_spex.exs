defmodule TodoMe.EditorBandShortWindowSpex do
  @moduledoc """
  The details editor's label band in a short window: every label it shows
  takes a press anywhere on it, and the press adds that label rather than
  ending the edit.

  From QA B-142 (shift 20261014-124001): in an 800×500 window the
  description stops shrinking at 80px, so the band ran down under the
  "ctrl+s saves" hint and the Cancel and Save buttons, which were drawn over
  it. A press on the bottom of a visible label pressed the button beneath:
  Save stored the edit without the label, Cancel threw the typed title away.

  Since the title bar went (T-95 part 2) the pane is 56 px taller in the
  same window, so the window is 800×444: there the band reaches Cancel and
  Save as it did at 800×500 before.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  @title "Fix the leaking tap"
  @vocabulary ~w(alpha bravo charlie delta echo foxtrot garden reading shopping urgent)
  @chosen ~w(errand home work)
  @markers ["#TODO", "TODO", "#todo", "todo"]

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  spex "The editor's label band in a short window",
    description: "a label drawn over Cancel or Save is the label, not the button",
    tags: [:edit, :tags, :resize] do
    scenario "a press on a label's lower edge at 800×444" do
      given_ "labels on offer and a TODO whose chips wrap, in a 444px window", context do
        MemexSeeder.write_as_another_client!("Old idea", "", @vocabulary)
        MemexSeeder.write_as_another_client!(@title, "kitchen", @chosen)
        ViewportResizer.resize(800, 444)
        Process.sleep(900)
        AppReset.reset_view!()
        Process.sleep(300)
        {:ok, Map.put(context, :uuid, AppReset.todo!(@title).uuid)}
      end

      when_ "the title is typed into and the Tags field is pressed", context do
        AppReset.click_todo!(@title)
        Process.sleep(600)
        Keyboard.type("e")
        assert AppReset.wait_for_view(fn view -> view.editing? end)
        Process.sleep(500)
        Keyboard.chord(:key_end)
        Keyboard.type(" draft")
        Process.sleep(200)

        # The press lands on the field's origin: that point less its
        # pane-local bounds is where the pane sits in the window.
        {cx, cy} = AppReset.click_element_at!(:tag_editor)
        Process.sleep(600)
        field = bounds!(:tag_editor)
        {:ok, Map.put(context, :offset, {cx - field.left, cy - field.top})}
      end

      then_ "a label in the band reaches down to Cancel or Save", context do
        buttons = [bounds!(:cancel_edit), bounds!(:save_todo)]

        overlap =
          Enum.find_value(@vocabulary, fn label ->
            case bounds({:tag_suggestion, label}) do
              nil -> nil
              bubble -> Enum.find_value(buttons, &intersection(bubble, &1)) |> tag(label)
            end
          end)

        assert overlap, "no label overlaps a button: the window is not short enough"
        {:ok, Map.put(context, :overlap, overlap)}
      end

      when_ "that label is pressed where it overlaps the button", context do
        {label, {x, y}} = context.overlap
        {dx, dy} = context.offset
        Probes.click(round(x + dx), round(y + dy))
        Process.sleep(500)
        {:ok, Map.put(context, :label, label)}
      end

      then_ "the edit is still open, and Save stores the title and the label", context do
        Process.sleep(300)

        assert AppReset.view().editing?,
               "the press on #{inspect(context.label)} ended the edit"

        # The button, not Ctrl+S: after a pick by mouse nothing has the
        # keyboard (QA B-143, a separate bug).
        Probes.click_element("save_todo")

        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo.title == @title <> " draft" and context.label in todo.tags
               end),
               "stored: #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)) |> summary())}"

        {:ok, context}
      end
    end
  end

  defp summary(todo), do: {todo.title, Enum.reject(todo.tags, &(&1 in @markers))}

  # A point inside both rectangles, 1px in from the shared edge: the part
  # of the label a person can see and press.
  defp intersection(a, b) do
    left = max(a.left, b.left)
    right = min(a.left + a.width, b.left + b.width)
    top = max(a.top, b.top)
    bottom = min(a.top + a.height, b.top + b.height)

    if right - left >= 2 and bottom - top >= 2,
      do: {(left + right) / 2, (top + bottom) / 2},
      else: nil
  end

  defp tag(nil, _label), do: nil
  defp tag(point, label), do: {label, point}

  defp bounds!(id), do: bounds(id) || raise("#{inspect(id)} is not registered")

  defp bounds(wanted) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    Enum.find_value(elements, fn element ->
      id = Map.get(element, "raw_id") || Map.get(element, :raw_id)

      if id == wanted or id == inspect(wanted) or id == to_string_safe(wanted) do
        b = Map.get(element, "bounds") || Map.get(element, :bounds)

        %{
          left: Map.get(b, "left") || Map.get(b, :left),
          top: Map.get(b, "top") || Map.get(b, :top),
          width: Map.get(b, "width") || Map.get(b, :width),
          height: Map.get(b, "height") || Map.get(b, :height)
        }
      end
    end)
  end

  defp to_string_safe(id) when is_atom(id), do: Atom.to_string(id)
  defp to_string_safe(id), do: inspect(id)
end
