defmodule TodoMe.Spex do
  @moduledoc "Restricted black-box boundary for Scenic acceptance scenarios."
  use Boundary, deps: [TodoMe, TodoMe.TestHelpers], exports: []
end
