Process.list()
|> Enum.filter(fn p -> match?({:dictionary, d} when is_list(d), Process.info(p, :dictionary)) and elem(Process.info(p, :dictionary), 1)[:"$initial_call"] == {Scenic.Scene, :init, 1} end)
|> Enum.flat_map(fn p ->
  try do
    s = :sys.get_state(p, 200)
    if s.module == TodoMe.GUI.Components.TodoDetailsPane,
      do: [{p, s.assigns.state.editor_field, s.assigns.state.blurred_field, s.assigns.state.view.mode}],
      else: []
  catch _, _ -> []
  end
end)
