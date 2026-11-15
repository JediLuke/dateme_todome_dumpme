# P2-01 persistence snapshot (shift 20261017-104001). Every TODO as
# {title, status, meta, tags, data, links-by-title, deleted?, history-sans-time},
# sorted, written to $P201_OUT or qa/.runtime/p201/out.txt. Run before and
# after `qa restart` and diff:
#   qa/bin/qa eval "$(sed "s#|| \"[^\"]*out.txt\"#|| \"$PWD/qa/.runtime/p201/before.txt\"#" qa/patches/persist_snapshot.exs)"
all = TodoMe.RadixCache.TodoStore.get_state().all
title = fn u -> case Enum.find(all, &(&1.uuid == u)) do nil -> {:missing, u}; o -> o.title end end
all
|> Enum.map(fn t ->
  links = (t.links || []) |> Enum.map(&{to_string(&1.kind), title.(&1.uuid)}) |> Enum.sort()
  hist = (t.history || []) |> Enum.map(fn h -> Map.drop(Map.new(h), [:at, "at", :timestamp, "timestamp"]) end)
  {t.title, t.status, t.meta, Enum.sort(t.tags || []), t.data, links, t.deleted?, hist}
end)
|> Enum.sort()
|> inspect(limit: :infinity, printable_limit: :infinity, pretty: true)
|> then(&File.write!(System.get_env("P201_OUT") || "/home/jedi/workbench/flx/dateme_todome_dumpme/qa/.runtime/p201/out.txt", &1))
