# Records every Scenic `{:_update_, param, opts}` (an in-place re-init) that
# reaches a live TextField, to qa/.runtime/update_trace.txt, for 30 s.
# Usage: qa/bin/qa eval 'Code.eval_file("qa/patches/update_trace.exs")'
# then drive the app within 30 s and `cat qa/.runtime/update_trace.txt`.
fields =
  for pid <- Process.list(),
      st = (try do :sys.get_state(pid, 100) catch _, _ -> nil end),
      match?(%{assigns: %{state: %ScenicWidgets.TextField.State{}}}, st),
      do: {pid, st.assigns.state.id}

ids = Map.new(fields)

# What each field was last started or updated with, from its parent's
# children table, so an update can say which keys changed.
base =
  for pid <- Process.list(),
      st = (try do :sys.get_state(pid, 100) catch _, _ -> nil end),
      match?(%Scenic.Scene{children: %{}}, st),
      {_name, {_top, cpid, _id, {_mod, param, _opts}}} <- st.children,
      Map.has_key?(ids, cpid),
      into: %{},
      do: {cpid, param}
File.write!("qa/.runtime/update_trace.txt", "tracing #{inspect(Map.values(ids))}\n")

deadline = System.monotonic_time(:millisecond) + 30_000

tracer =
  spawn(fn ->
    loop = fn loop, last ->
      receive do
        {:trace, pid, :receive, {:_update_, param, opts}} ->
          old = Map.get(last, pid, %{})

          changed =
            for k <- Enum.uniq(Map.keys(old) ++ Map.keys(param)),
                Map.get(old, k) != Map.get(param, k),
                do: {k, Map.get(old, k), Map.get(param, k)}

          line = "#{inspect(ids[pid])} changed=#{inspect(changed, limit: :infinity)} opts=#{inspect(opts)}\n"
          File.write!("qa/.runtime/update_trace.txt", line, [:append])
          loop.(loop, Map.put(last, pid, param))

        {:trace, _, _, _} ->
          if System.monotonic_time(:millisecond) < deadline, do: loop.(loop, last), else: :done
      after
        30_000 -> :done
      end
    end

    loop.(loop, base)
  end)

# A tracer from an earlier run still inside its 30 s holds the fields.
for {pid, _} <- fields do
  case :erlang.trace_info(pid, :tracer) do
    {:tracer, old} when is_pid(old) -> Process.exit(old, :kill)
    _ -> :ok
  end
end

Process.sleep(50)
for {pid, _} <- fields, do: :erlang.trace(pid, true, [:receive, {:tracer, tracer}])
:ok
