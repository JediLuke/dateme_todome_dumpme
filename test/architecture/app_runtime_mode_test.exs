defmodule TodoMe.AppRuntimeModeTest do
  @moduledoc """
  The two runtime modes are asserted by inspecting the child list rather than
  by booting: what matters is the contract (`:standalone` owns the viewport,
  `:headless` does not), and booting Memelex to learn it would be slow and
  would couple this test to storage.
  """
  use ExUnit.Case, async: false

  setup do
    previous = Application.get_env(:todo_me, :runtime_mode)

    on_exit(fn ->
      case previous do
        nil -> Application.delete_env(:todo_me, :runtime_mode)
        mode -> Application.put_env(:todo_me, :runtime_mode, mode)
      end
    end)

    :ok
  end

  test "standalone owns Scenic, headless does not" do
    standalone = TodoMe.App.children_for(:standalone)
    headless = TodoMe.App.children_for(:headless)

    assert Enum.any?(standalone, &match?({Scenic, _}, &1))
    refute Enum.any?(headless, &match?({Scenic, _}, &1))
  end

  test "both modes run the stores and the memex event bridge" do
    for mode <- [:standalone, :headless] do
      children = TodoMe.App.children_for(mode)
      assert Enum.any?(children, &match?({TodoMe.RadixCache.Supervisor, _}, &1))
      assert Enum.any?(children, &match?({TodoMe.Memex.EventListener, _}, &1))
    end
  end

  test "standalone points Scenic at the root scene" do
    assert {Scenic, [config]} =
             Enum.find(TodoMe.App.children_for(:standalone), &match?({Scenic, _}, &1))

    assert config[:default_scene] == {TodoMe.GUI.RootScene, []}
  end

  test "an unknown runtime mode raises rather than defaulting" do
    Application.put_env(:todo_me, :runtime_mode, :host_product)
    assert_raise ArgumentError, fn -> TodoMe.App.runtime_mode() end
  end
end
