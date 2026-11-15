# QA probe (shift 20261017-102001): a keyboard opener followed by typing.
# `/` focuses search, `n` opens New TODO; a typist's next key comes 30-120 ms
# later. What reached the store?
for {opener, word} <- [{"/", "cobalt"}, {"n", "check"}], g <- [0, 30, 60, 100, 150] do
  TodoMe.TestHelpers.AppReset.reset!()
  Process.sleep(900)
  QaDriver.type(opener)
  Process.sleep(g)
  QaDriver.type(word)
  Process.sleep(800)
  s = Scenic.PubSub.get(:radix_todos)
  v = Scenic.PubSub.get(:radix_todo_view)
  draft = ScenicMcp.Query.rendered_text_list() |> Enum.filter(&String.contains?(to_string(&1), String.slice(word, 1..-1//1)))
  IO.puts("#{opener}+#{word} gap=#{g}ms search=#{inspect(s.search)} focus=#{inspect(v.focus)} mode=#{inspect(v.mode)} dialog=#{inspect(v.dialog)} texts=#{inspect(draft)}")
end
TodoMe.TestHelpers.AppReset.reset!()
