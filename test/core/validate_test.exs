defmodule TodoMe.Core.ValidateTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Validate

  test "requires a nonblank title" do
    assert Validate.new_todo_form(%{title: ""}) == {:error, "Title is required"}
    assert Validate.new_todo_form(%{title: "  \n"}) == {:error, "Title is required"}
    assert Validate.new_todo_form(%{title: "Ship it"}) == :ok
  end
end
