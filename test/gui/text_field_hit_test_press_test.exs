defmodule TodoMe.GUI.TextFieldHitTestPressTest do
  @moduledoc """
  Every `ScenicWidgets.TextField` TodoMe opens takes only the press the hit
  test gives it (U-146 item 3; T-122, T-123, T-85, T-110, T-124).

  Without contrib's `hit_test_press: true` a field requests every press and
  takes any inside its frame, whatever is drawn over it: a press on a
  dialog's button or scrim also focused the field under it, and the letters
  typed next were stored where nobody asked (F-031, F-032, F-033). The option
  is off by default, because Quillex shares the widget, so a field added or
  rebuilt without it brings the bug back silently.

  The rule, read from `lib/gui`'s source:

    * a field is opened only through `NamedComponent.add/4`, with a literal
      param map holding `hit_test_press: true`;
    * nothing else names `TextField` (an `add_to_graph`, a bare
      `{TextField, param}` child), because no rule could see its param.

  `alias` directives and strings (docs) are not uses.
  """
  use ExUnit.Case, async: true

  @lib_gui Path.expand("../../lib/gui", __DIR__)

  test "every TextField in lib/gui is opened through NamedComponent.add with hit_test_press: true" do
    findings =
      @lib_gui
      |> Path.join("**/*.ex")
      |> Path.wildcard()
      |> Enum.flat_map(fn path -> scan(File.read!(path), Path.relative_to_cwd(path)) end)

    flagged = for {:ok, where} <- findings, do: where
    wrong = for {kind, where} <- findings, kind != :ok, do: {kind, where}

    assert wrong == [],
           "a TextField opened without `hit_test_press: true` (or outside NamedComponent.add) " <>
             "takes presses meant for whatever is drawn over it:\n" <>
             Enum.map_join(wrong, "\n", fn {kind, where} -> "  #{kind}: #{where}" end)

    # The search field, New TODO's four and the pane's six: if this drops,
    # the scan stopped seeing them, not the app losing them.
    assert length(flagged) >= 11, "the scan found only #{length(flagged)}: #{inspect(flagged)}"
  end

  describe "the scan itself" do
    test "a field opened without the option is reported" do
      source = """
      defmodule Probe do
        alias ScenicWidgets.TextField
        def build(graph) do
          graph
          |> NamedComponent.add(TextField, %{id: :probe, mode: :single_line}, id: :probe)
        end
      end
      """

      assert [{:missing_option, "probe.ex:5"}] = scan(source, "probe.ex")
    end

    test "the option set to false, or a param that isn't a literal map, is reported" do
      source = """
      defmodule Probe do
        alias ScenicWidgets.{DatePicker, TextField}
        def build(graph, param) do
          graph
          |> NamedComponent.add(TextField, %{id: :a, hit_test_press: false}, id: :a)
          |> TodoMe.GUI.NamedComponent.add(TextField, param, id: :b)
        end
      end
      """

      assert [{:missing_option, "probe.ex:5"}, {:missing_option, "probe.ex:6"}] =
               scan(source, "probe.ex")
    end

    test "a field added any other way is reported" do
      source = """
      defmodule Probe do
        def build(graph) do
          graph
          |> ScenicWidgets.TextField.add_to_graph(%{id: :a, hit_test_press: true}, id: :a)
          |> Scenic.Primitive.Component.add_to_graph({ScenicWidgets.TextField, %{}, "b"}, [])
        end
      end
      """

      assert [
               {:not_through_named_component, "probe.ex:4"},
               {:not_through_named_component, "probe.ex:5"}
             ] =
               scan(source, "probe.ex")
    end

    test "a flagged field passes, piped or not; aliases, docs and TextField.State are not uses" do
      source = ~S'''
      defmodule Probe do
        @moduledoc "graph |> TextField.add_to_graph(...)"
        alias ScenicWidgets.TextField
        alias ScenicWidgets.TextField.State
        def build(graph) do
          graph = NamedComponent.add(graph, TextField, %{id: :a, hit_test_press: true}, id: :a)
          graph |> NamedComponent.add(TextField, %{hit_test_press: true, id: :b}, id: :b)
        end
        def text(%State{} = state), do: state
      end
      '''

      assert [{:ok, "probe.ex:6"}, {:ok, "probe.ex:7"}] = scan(source, "probe.ex")
    end
  end

  # Every TextField use in `source`, in line order: `{:ok | :missing_option |
  # :not_through_named_component, "file:line"}`.
  defp scan(source, file) do
    {_ast, found} =
      source
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {:alias, _meta, _args}, acc ->
          {:skipped, acc}

        {{:., _, [named, :add]}, meta, args} = node, acc ->
          case {named_component?(named), field_param(args)} do
            {true, {:field, param}} ->
              kind = if flagged?(param), do: :ok, else: :missing_option
              {:skipped, [{kind, "#{file}:#{meta[:line]}"} | acc]}

            _ ->
              {node, acc}
          end

        {:__aliases__, meta, parts} = node, acc ->
          if List.last(parts) == :TextField,
            do: {node, [{:not_through_named_component, "#{file}:#{meta[:line]}"} | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    found
    |> Enum.reverse()
    |> Enum.uniq()
  end

  defp named_component?({:__aliases__, _, parts}), do: List.last(parts) == :NamedComponent
  defp named_component?(_), do: false

  # `add(graph, module, param, opts)`, or piped `add(module, param, opts)`.
  defp field_param([_graph, module, param, _opts]), do: field_param([module, param, []])

  defp field_param([{:__aliases__, _, parts}, param, _opts]) do
    if List.last(parts) == :TextField, do: {:field, param}, else: :other
  end

  defp field_param(_), do: :other

  defp flagged?({:%{}, _, pairs}), do: Keyword.get(pairs, :hit_test_press) == true
  defp flagged?(_), do: false
end
