defmodule TodoMe.RadixCache.ViewStore do
  @moduledoc "Owns TodoMe's retained UI-chrome snapshot."

  use GenServer

  alias TodoMe.RadixCache.Sources

  @empty_form %{title: "", description: "", priority: nil, status: "pending"}
  @initial %{
    mode: :list,
    selected_uuid: nil,
    edit_description?: false,
    creating_new_todo?: false,
    new_todo_form: @empty_form,
    form_error: nil
  }

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)
  def get_state, do: Scenic.PubSub.get(Sources.view())

  def show_list, do: GenServer.cast(__MODULE__, :show_list)
  def show_kanban, do: GenServer.cast(__MODULE__, :show_kanban)

  def open_details(uuid) when is_binary(uuid) do
    GenServer.cast(__MODULE__, {:open_details, uuid})
  end

  def close_details, do: GenServer.cast(__MODULE__, :close_details)

  def set_edit_description(value) when is_boolean(value) do
    GenServer.cast(__MODULE__, {:set_edit_description, value})
  end

  def open_new_todo_dialog, do: GenServer.cast(__MODULE__, :open_new_todo_dialog)
  def cancel_new_todo_dialog, do: GenServer.cast(__MODULE__, :cancel_new_todo_dialog)
  def close_new_todo_dialog, do: GenServer.cast(__MODULE__, :close_new_todo_dialog)

  def update_new_todo_form(field, value)
      when field in [:title, :description] and is_binary(value) do
    GenServer.cast(__MODULE__, {:update_new_todo_form, field, value})
  end

  def update_new_todo_form(:priority, value)
      when is_nil(value) or (is_integer(value) and value >= 1) do
    GenServer.cast(__MODULE__, {:update_new_todo_form, :priority, value})
  end

  def update_new_todo_form(:status, value)
      when value in ["pending", "in_progress", "blocked", "done", "cancelled"] do
    GenServer.cast(__MODULE__, {:update_new_todo_form, :status, value})
  end

  def set_form_error(message) when is_binary(message) or is_nil(message) do
    GenServer.cast(__MODULE__, {:set_form_error, message})
  end

  def sync, do: GenServer.call(__MODULE__, :sync)

  @impl GenServer
  def init(:ok) do
    Scenic.PubSub.register(Sources.view())
    Scenic.PubSub.publish(Sources.view(), @initial)
    {:ok, %{view: @initial}}
  end

  @impl GenServer
  def handle_call(:sync, _from, state), do: {:reply, state.view, state}

  @impl GenServer
  def handle_cast(:show_list, state), do: {:noreply, publish(state, %{state.view | mode: :list})}

  def handle_cast(:show_kanban, state),
    do: {:noreply, publish(state, %{state.view | mode: :kanban})}

  def handle_cast({:open_details, uuid}, state) do
    {:noreply, publish(state, %{state.view | selected_uuid: uuid, edit_description?: false})}
  end

  def handle_cast(:close_details, state) do
    {:noreply, publish(state, %{state.view | selected_uuid: nil, edit_description?: false})}
  end

  def handle_cast({:set_edit_description, value}, state) do
    {:noreply, publish(state, %{state.view | edit_description?: value})}
  end

  def handle_cast(:open_new_todo_dialog, state) do
    view = %{
      state.view
      | creating_new_todo?: true,
        new_todo_form: @empty_form,
        form_error: nil
    }

    {:noreply, publish(state, view)}
  end

  def handle_cast(:cancel_new_todo_dialog, state) do
    view = %{
      state.view
      | creating_new_todo?: false,
        new_todo_form: @empty_form,
        form_error: nil
    }

    {:noreply, publish(state, view)}
  end

  def handle_cast(:close_new_todo_dialog, state) do
    {:noreply, publish(state, %{state.view | creating_new_todo?: false})}
  end

  def handle_cast({:update_new_todo_form, field, value}, state) do
    form = Map.put(state.view.new_todo_form, field, value)
    {:noreply, publish(state, %{state.view | new_todo_form: form})}
  end

  def handle_cast({:set_form_error, message}, state) do
    {:noreply, publish(state, %{state.view | form_error: message})}
  end

  defp publish(state, new_view) do
    Scenic.PubSub.publish(Sources.view(), new_view)
    %{state | view: new_view}
  end
end
