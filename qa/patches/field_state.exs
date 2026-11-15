# Dumps every live ScenicWidgets.TextField's caret/scroll/frame/focus to
# qa/.runtime/field_state.txt (qa eval truncates long results).
# Usage: qa/bin/qa eval 'Code.eval_file("qa/patches/field_state.exs")'
rows =
  for pid <- Process.list(),
      {:dictionary, dict} <- [Process.info(pid, :dictionary)],
      String.contains?(inspect(Keyword.get(dict, :"$initial_call")), "Scenic.Scene"),
      st = (try do :sys.get_state(pid, 200) catch _, _ -> nil end),
      match?(%{assigns: %{state: %ScenicWidgets.TextField.State{}}}, st) do
    s = st.assigns.state
    "#{inspect(s.id)} focused=#{s.focused} cursor_visible=#{inspect(Map.get(s, :cursor_visible))} " <>
      "cursor=#{inspect(s.cursor)} text=#{inspect(ScenicWidgets.TextField.State.get_text(s))} " <>
      "frame=#{inspect({s.frame.pin, s.frame.size})} scroll_x=#{s.scroll.offset_x} " <>
      "render_window=#{inspect(Map.get(s, :render_window))}"
  end

File.write!("qa/.runtime/field_state.txt", Enum.join(rows, "\n") <> "\n")
length(rows)
