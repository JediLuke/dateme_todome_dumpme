defmodule TodoMe.GUI.NamedComponent do
  @moduledoc """
  Adds a child component under a **stable name**, so rebuilding a graph does
  not destroy and recreate it.

  ## The bug this exists to prevent

  `Scenic.Component.add_to_graph/3` — the call every widget documents — builds
  a `{module, param}` pair, and `Scenic.Primitive.Component.validate/1` fills
  in the missing third element itself:

      def validate({mod, param}) do
        name =
          @name_length
          |> :crypto.strong_rand_bytes()
          |> Base.url_encode64(padding: false)

        validate({mod, param, name})
      end

  **A fresh random name, on every call.** And `Scenic.Scene` matches running
  children against a new graph *by that name* — `start_children` is every name
  it has not seen, `stop_children` every running name the new graph lacks, and
  only an exact name match gets `{:_update_, param, opts}` instead.

  So two structurally identical renders share no names at all, and every full
  graph rebuild stops every child and starts a replacement. When a stop lands
  inside a start, Scenic logs

      Scene exited or crashed before it was done initializing.
      module: ScenicWidgets.DatePicker, reason: :shutdown

  which `fail_on_error_logs` turns into a failed spex, in whichever spex
  happened to be running. That is the intermittent that cost most of
  2026-08-30, and it explains why it moved between `Button`, `TextField` and
  `DatePicker` as each was touched, and why it had nothing to do with which
  spex "owned" it.

  It is also why the received wisdom — quillex's "incremental updates are safe
  when no components are deleted", this repo's `CoalescedRender` — is about
  *rebuilding less often*. That reduces the churn without removing it. Naming
  removes it: the same name across two renders is the same process, updated in
  place, however many times the parent rebuilds.

  ## Use

      graph
      |> NamedComponent.add(ScenicWidgets.TextField, param, id: :search_field, translate: {x, y})

  The name is taken from `:id`, which every call site already passes and which
  is unique within its parent's graph — the same atom Scenic's semantic table
  exposes, so `click_element("search_field")` is unaffected.
  """

  @doc """
  Adds `module` to `graph` under a name derived from `opts[:id]`.

  `opts` are the usual primitive options and must include `:id`.
  """
  def add(graph, module, param, opts) do
    {name, opts} = Keyword.pop(opts, :name)

    name =
      case {name, Keyword.fetch(opts, :id)} do
        {name, _} when is_binary(name) ->
          name

        {nil, {:ok, id}} ->
          to_string(id)

        {nil, :error} ->
          raise ArgumentError,
                "#{inspect(module)} needs an :id to name it by — without one Scenic " <>
                  "invents a random name and the component is destroyed on the next rebuild"
      end

    Scenic.Primitive.Component.add_to_graph(graph, {module, param, name}, opts)
  end
end
