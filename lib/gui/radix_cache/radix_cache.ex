defmodule TodoMe.RadixCache do
  @moduledoc "Persistent retained-snapshot stores forming TodoMe's store line."

  use Boundary,
    deps: [TodoMe.Core, TodoMe.Memex],
    exports: [Sources, TodoStore, ViewStore, Supervisor, SettingsFile, EditDraftStore]
end
