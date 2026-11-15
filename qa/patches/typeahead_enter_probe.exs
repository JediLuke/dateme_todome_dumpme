# QA probe (shift 20261017-102001): rapid subtask entry (Enter, then the next
# title at once), and the editor's Tab from title to description.
title = fn -> Scenic.PubSub.get(:radix_todos).all end
for g <- [0, 40, 100] do
  TodoMe.TestHelpers.AppReset.reset!()
  Process.sleep(900)
  QaDriver.click(400, 135)
  Process.sleep(900)
  QaDriver.click(980, 795)
  Process.sleep(300)
  QaDriver.type("subone\n")
  Process.sleep(g)
  QaDriver.type("subtwo\n")
  Process.sleep(g)
  QaDriver.type("subthree\n")
  Process.sleep(1200)
  subs = title.() |> Enum.map(& &1.title) |> Enum.filter(&String.starts_with?(&1, "sub"))
  v = Scenic.PubSub.get(:radix_todo_view)
  IO.puts("subtasks gap=#{g}ms focus=#{inspect(v.focus)} saved=#{inspect(subs)}")
end
for g <- [0, 40, 100] do
  TodoMe.TestHelpers.AppReset.reset!()
  Process.sleep(900)
  QaDriver.click(400, 135)
  Process.sleep(900)
  QaDriver.key("e")
  Process.sleep(500)
  QaDriver.type("X")
  QaDriver.key("tab")
  Process.sleep(g)
  QaDriver.type("Ydesc")
  Process.sleep(800)
  v = Scenic.PubSub.get(:radix_todo_view)
  texts = ScenicMcp.Query.rendered_text_list() |> Enum.map(&to_string/1) |> Enum.filter(&String.match?(&1, ~r/X|Ydesc|desc/))
  IO.puts("editor gap=#{g}ms focus=#{inspect(v.focus)} mode=#{inspect(v.mode)} texts=#{inspect(texts)}")
end
TodoMe.TestHelpers.AppReset.reset!()
