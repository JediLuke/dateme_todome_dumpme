# QA probe (shift 20261017-102001): a typist's burst "/cob⏎⏎" (search, back
# to the list, open the match) and "/pla⏎j⏎", at 0-60 ms between keys.
for {burst, g} <- [{"/cob\n\n", 0}, {"/cob\n\n", 40}, {"/pla\nj\n", 0}, {"/pla\nj\n", 40}] do
  TodoMe.TestHelpers.AppReset.reset!()
  Process.sleep(900)
  burst |> String.graphemes() |> Enum.each(fn k -> QaDriver.type(k); Process.sleep(g) end)
  Process.sleep(900)
  s = Scenic.PubSub.get(:radix_todos)
  v = Scenic.PubSub.get(:radix_todo_view)
  open = Enum.find(s.all, &(&1.uuid == v.selected_uuid))
  IO.puts("#{inspect(burst)} gap=#{g}ms search=#{inspect(s.search)} focus=#{inspect(v.focus)} open=#{inspect(open && open.title)}")
end
TodoMe.TestHelpers.AppReset.reset!()
