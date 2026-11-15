# Each live TextField's own frame width, to qa/.runtime/field_widths.txt.
# Usage: qa/bin/qa eval 'Code.eval_file("qa/patches/field_widths.exs"); :ok'
lines =
  for pid <- Process.list(),
      st = (try do :sys.get_state(pid, 100) catch _, _ -> nil end),
      match?(%{assigns: %{state: %ScenicWidgets.TextField.State{}}}, st),
      do: "#{inspect(st.assigns.state.id)} width=#{st.assigns.state.frame.size.width}"

File.write!("qa/.runtime/field_widths.txt", Enum.join(lines, "\n") <> "\n")
