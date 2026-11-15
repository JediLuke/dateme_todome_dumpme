defmodule TodoMe.Core.ValidUtf8Test do
  @moduledoc """
  QA B-445/B-446: bytes that aren't UTF-8, from a paste or from storage,
  killed whatever drew them. Each run of stray bytes is read as Latin-1.
  """
  use ExUnit.Case, async: true

  alias TodoMe.Core.Validate

  test "valid UTF-8 comes back unchanged" do
    assert Validate.valid_utf8("café ☕ \e\0") == "café ☕ \e\0"
  end

  test "a Latin-1 byte is read as its character" do
    assert Validate.valid_utf8(<<"caf", 0xE9>>) == "café"
  end

  test "only the invalid runs are reread; valid UTF-8 around them stays" do
    assert Validate.valid_utf8(<<"naïve ", 0xFF, " bad", 0xC3, "(x">>) == "naïve ÿ badÃ(x"
  end

  test "the result is always valid UTF-8" do
    assert String.valid?(Validate.valid_utf8(<<0x80, 0xC0, 0xFE, 0xFF, 0xF0, 0x9F>>))
  end
end
