alias ScenicMcp.Probes
alias TodoMe.TestHelpers.AppReset
pt = fn id ->
  {:ok, %{position: %{x: x, y: y}}} = ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)})
  {x, y}
end
{bx, by} = pt.(:blocker_pick_field)
{sx, sy} = pt.(:subtask_field)
Scenic.PubSub.subscribe(:radix_todo_view)
:erlang.trace_pattern({TodoMe.RadixCache.ViewStore, :set_focus, 1}, [{:_, [], [{:message, {:caller}}]}], [:global])
:erlang.trace_pattern({TodoMe.RadixCache.ViewStore, :release_focus, 1}, [{:_, [], [{:message, {:caller}}]}], [:global])
:erlang.trace_pattern(:receive, [{[:_, :_, :open_held], [], []}, {[:_, :_, :keep_picking_blocker], [], []}, {[:_, :_, :keep_picking_parent], [], []}, {[:_, :_, {:settle_field_press, :_, :_, :_}], [], []}], [])
:erlang.trace(:all, true, [:call, :receive])
drain = fn drain, acc ->
  receive do
    {{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}} ->
      drain.(drain, [{System.monotonic_time(:millisecond), view.focus} | acc])
    {:trace, _pid, :call, {_m, f, args}, caller} ->
      drain.(drain, [{System.monotonic_time(:millisecond), {f, args, caller}} | acc])
    {:trace, _pid, :receive, msg} ->
      drain.(drain, [{System.monotonic_time(:millisecond), {:got, (if is_tuple(msg), do: elem(msg, 0), else: msg)}} | acc])
    _other -> drain.(drain, acc)
  after 0 -> Enum.reverse(acc)
  end
end
drain.(drain, [])
results =
  for _try <- 1..tries do
    Probes.click(bx + 40, by + 8)
    Process.sleep(300)
    drain.(drain, [])
    Probes.send_text("gar")
    t0 = System.monotonic_time(:millisecond)
    Probes.click(sx + 40, sy + 8)
    Process.sleep(1500)
    trace = drain.(drain, []) |> Enum.map(fn {t, f} -> {t - t0, f} end) |> Enum.map(&elem(&1, 1)) |> Enum.dedup()
    {AppReset.view().focus, trace}
  end
Scenic.PubSub.unsubscribe(:radix_todo_view)
:erlang.trace(:all, false, [:call, :receive])
:erlang.trace_pattern(:receive, true, [])
:erlang.trace_pattern({TodoMe.RadixCache.ViewStore, :_, :_}, false, [:global])
fails = Enum.reject(results, &(elem(&1, 0) == :subtask))
ok = Enum.find(results, &(elem(&1, 0) == :subtask))
%{fails: fails, one_ok: ok, n_fail: length(fails)}
