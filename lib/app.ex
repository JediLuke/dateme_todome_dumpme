defmodule TodoMe.App do
  @moduledoc false

  use Application

  @window_title if Mix.env() == :test, do: "TodoMe (test)", else: "TodoMe"
  @test_env? Mix.env() == :test
  @default_resolution {1680, 1005}

  @impl Application
  def start(_type, _args) do
    mode = runtime_mode()
    if boot_memelex?(mode), do: TodoMe.Memex.Boot.start!()
    Supervisor.start_link(children_for(mode), strategy: :one_for_one)
  end

  def runtime_mode do
    case Application.get_env(:todo_me, :runtime_mode, :standalone) do
      mode when mode in [:standalone, :headless] -> mode
      mode -> raise ArgumentError, "invalid TodoMe runtime mode: #{inspect(mode)}"
    end
  end

  def children_for(:standalone) do
    [
      {TodoMe.RadixCache.Supervisor, []},
      {TodoMe.Memex.EventListener, []},
      {Scenic, [scenic_config()]}
    ]
  end

  def children_for(:headless) do
    [
      {TodoMe.RadixCache.Supervisor, []},
      {TodoMe.Memex.EventListener, []}
    ]
  end

  def scenic_config do
    [
      name: :main_viewport,
      size: window_size(),
      default_scene: {TodoMe.GUI.RootScene, []},
      drivers: [
        [
          name: :scenic_driver,
          module: Scenic.Driver.Local,
          window: [title: @window_title, resizeable: true],
          on_close: {TodoMe.GUI.CloseGuard, :on_close, []}
        ]
      ]
    ]
  end

  defp boot_memelex?(mode) do
    Application.get_env(:todo_me, :boot_memelex?, mode == :standalone)
  end

  defp window_size do
    if @test_env? do
      Application.get_env(:todo_me, :test_window_size, @default_resolution)
    else
      @default_resolution
    end
  end
end
