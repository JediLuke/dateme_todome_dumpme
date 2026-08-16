defmodule TodoMe.Core.Validate do
  @moduledoc "Validation at GUI choreography boundaries."

  def new_todo_form(%{title: title}) when is_binary(title) do
    if String.trim(title) == "", do: {:error, "Title is required"}, else: :ok
  end
end
