defmodule TodoMe.Core.Status do
  @moduledoc """
  Canonical TODO status vocabulary, sourced from `Memelex.TidBit.todo_statuses/0`
  so every memex client agrees. `nil` means untriaged and is a valid value.
  """

  @all Memelex.TidBit.todo_statuses()

  @doc "The persisted status strings, in board order."
  def all, do: @all

  def valid?(nil), do: true
  def valid?(status), do: status in @all

  @doc "Human label for a status (or nil)."
  def label(nil), do: "Untriaged"
  def label("in_progress"), do: "In progress"
  def label(status) when is_binary(status), do: String.capitalize(status)

  @doc "`{label, value}` pairs for dropdowns, untriaged first."
  def options, do: [{label(nil), nil} | Enum.map(@all, &{label(&1), &1})]
end
