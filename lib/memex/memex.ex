defmodule TodoMe.Memex do
  @moduledoc "The exclusive boundary for calls into the Memelex application."

  use Boundary,
    deps: [TodoMe.Core],
    exports: [TODOs, Boot, EventListener],
    dirty_xrefs: [Memelex.My.TODOs, TodoMe.RadixCache.TodoStore, TodoMe.RadixCache.ViewStore]
end
