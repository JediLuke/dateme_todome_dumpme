# Counts how often each live TextField's caret visibility flips in 2 s,
# sampling every 10 ms. One blink timer at 500 ms gives ~4 flips; each extra
# timer adds ~4 more. Writes qa/.runtime/blink_rate.txt.
# Usage: qa/bin/qa eval 'Code.eval_file("qa/patches/blink_rate.exs")'
fields =
  for pid <- Process.list(),
      st = (try do :sys.get_state(pid, 100) catch _, _ -> nil end),
      match?(%{assigns: %{state: %ScenicWidgets.TextField.State{}}}, st),
      do: {st.assigns.state.id, pid}

flips =
  for {id, pid} <- fields do
    samples =
      for _ <- 1..200 do
        Process.sleep(10)
        :sys.get_state(pid).assigns.state.cursor_visible
      end

    n = samples |> Enum.chunk_every(2, 1, :discard) |> Enum.count(fn [a, b] -> a != b end)
    on = Enum.count(samples, & &1)
    "#{inspect(id)} flips_in_2s=#{n} visible_samples=#{on}/200"
  end

File.write!("qa/.runtime/blink_rate.txt", Enum.join(flips, "\n") <> "\n")
