defmodule TodoMe.Core.StatusTest do
  use ExUnit.Case, async: true

  alias TodoMe.Core.Status

  test "the vocabulary is memelex's, in board order" do
    assert Status.all() == Memelex.TidBit.todo_statuses()
    assert Status.all() == ~w(in_progress blocked done cancelled)
  end

  test "nil is a valid status and means untriaged" do
    assert Status.valid?(nil)
    assert Status.label(nil) == "Untriaged"
  end

  test "anything outside the vocabulary is rejected, including the retired \"pending\"" do
    refute Status.valid?("pending")
    refute Status.valid?("")
    refute Status.valid?(:done)
  end

  test "labels are human, and in_progress is not mangled" do
    assert Status.label("in_progress") == "In progress"
    assert Status.label("blocked") == "Blocked"
  end

  test "dropdown options put untriaged first and pair label with stored value" do
    assert Status.options() == [
             {"Untriaged", nil},
             {"In progress", "in_progress"},
             {"Blocked", "blocked"},
             {"Done", "done"},
             {"Cancelled", "cancelled"}
           ]
  end
end
