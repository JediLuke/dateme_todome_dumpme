defmodule TodoMe.StableOrderSpex do
  @moduledoc """
  Editing a TODO doesn't move it: rows that tie in the sort keep their order.

  From QA B-065 (shift 20261013-154001): the store held the collection in the
  order Memelex returned it, which groups records by status. Under the
  Default sort that order is the list, and under every other sort it decides
  the ties, so completing a TODO (or changing its status) sent it to another
  row.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "Stable order", description: "a write leaves the row order alone", tags: [:sort] do
    scenario "completing a TODO under the Default sort" do
      given_ "the whole list, sorted Default", context do
        AppReset.reset!()
        AppReset.reset_view!()
        AppReset.choose_option!(:sort_select, 0)

        assert AppReset.wait_for_todos(fn snap -> snap.sort == :default end),
               "the Sort dropdown never chose Default"

        {:ok, Map.put(context, :order, order())}
      end

      when_ "the third row is clicked and completed with space", context do
        third = Enum.at(context.order, 2)
        [title] = titles([third])
        AppReset.click_todo!(title)
        assert AppReset.wait_for_todos(fn snap -> snap.cursor == third end)

        Keyboard.type(" ")
        assert AppReset.wait_for_todos(fn _ -> status_of(third) == "done" end)

        {:ok, context}
      end

      then_ "every row is where it was", context do
        assert order() == context.order,
               "the rows moved: #{inspect(titles(context.order))} → #{inspect(titles(order()))}"

        {:ok, context}
      end
    end
  end

  # What the screen shows: the published snapshot's visible rows.
  defp order do
    Process.sleep(200)
    %{visible: visible} = Scenic.PubSub.get(:radix_todos)
    Enum.map(visible, & &1.uuid)
  end

  defp titles(uuids) do
    %{all: all} = Scenic.PubSub.get(:radix_todos)
    Enum.map(uuids, fn uuid -> Enum.find_value(all, &(&1.uuid == uuid && &1.title)) end)
  end

  defp status_of(uuid) do
    %{all: all} = Scenic.PubSub.get(:radix_todos)
    Enum.find_value(all, &(&1.uuid == uuid && &1.status))
  end
end
