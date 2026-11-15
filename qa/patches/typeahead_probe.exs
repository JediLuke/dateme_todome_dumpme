# QA lead (shift 20261017-095001, P2-08 pass 2): how soon after a press on a
# field does a typed key land? Run on `:77` with the app up:
#   qa/bin/qa eval 'Code.eval_file("/home/jedi/workbench/flx/dateme_todome_dumpme/qa/patches/typeahead_probe.exs")'
# "check" also shows whether an early `c` key press reaches the list keymap
# (calendar) while the root still holds focus :list. Untried: the reset
# between rounds may itself need a settle; check `qa errors` after.
# Click the search box, wait G ms, type; what reached the store?
for {x, y, word} <- [{140, 82, "cobalt"}, {140, 82, "check"}], g <- [0, 20, 50, 100, 200] do
  TodoMe.TestHelpers.AppReset.reset!()
  Process.sleep(900)
  QaDriver.click(x, y)
  Process.sleep(g)
  QaDriver.type(word)
  Process.sleep(800)
  s = Scenic.PubSub.get(:radix_todos)
  v = Scenic.PubSub.get(:radix_todo_view)
  IO.puts("#{word} gap=#{g}ms search=#{inspect(s.search)} focus=#{inspect(v.focus)} mode=#{inspect(v.mode)} dialog=#{inspect(v.dialog)}")
end
