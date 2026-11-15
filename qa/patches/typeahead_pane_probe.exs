# QA probe (shift 20261017-102001): click a details-pane field, wait G ms,
# type "check". Do early keys drop, or leak to the list keymap (`c` calendar,
# `e` editor, `k` cursor)?
fields = [{"subtask", 980, 795}, {"make-subtask-of", 1380, 795}, {"blocked-by", 1320, 947}]
for {name, x, y} <- fields, g <- [0, 30, 60, 100] do
  TodoMe.TestHelpers.AppReset.reset!()
  Process.sleep(900)
  QaDriver.click(400, 135)
  Process.sleep(900)
  QaDriver.click(x, y)
  Process.sleep(g)
  QaDriver.type("check")
  Process.sleep(800)
  v = Scenic.PubSub.get(:radix_todo_view)
  texts = ScenicMcp.Query.rendered_text_list() |> Enum.map(&to_string/1) |> Enum.filter(&String.contains?(&1, "eck"))
  IO.puts("#{name} gap=#{g}ms focus=#{inspect(v.focus)} mode=#{inspect(v.mode)} dialog=#{inspect(v.dialog)} texts=#{inspect(texts)}")
end
TodoMe.TestHelpers.AppReset.reset!()
