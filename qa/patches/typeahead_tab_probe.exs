# QA probe (shift 20261017-102001): Tab between dialog fields, then type at
# once. A typist's Tab-to-next-key is 30-100 ms.
for g <- [0, 30, 60] do
  TodoMe.TestHelpers.AppReset.reset!()
  Process.sleep(900)
  QaDriver.type("n")
  Process.sleep(300)
  QaDriver.type("Title one")
  QaDriver.key("tab")
  Process.sleep(g)
  QaDriver.type("desc two")
  QaDriver.key("tab")
  Process.sleep(g)
  QaDriver.type("tagthree")
  Process.sleep(800)
  v = Scenic.PubSub.get(:radix_todo_view)
  texts = ScenicMcp.Query.rendered_text_list() |> Enum.map(&to_string/1) |> Enum.filter(&String.match?(&1, ~r/one|two|three/))
  IO.puts("dialog gap=#{g}ms focus=#{inspect(v.focus)} dialog=#{inspect(v.dialog)} texts=#{inspect(texts)}")
end
TodoMe.TestHelpers.AppReset.reset!()
