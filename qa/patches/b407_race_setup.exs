alias TodoMe.RadixCache.TodoStore
alias TodoMe.TestHelpers.AppReset
TodoStore.set_sort(:default)
for t <- ["Garden bed one", "Garden bed two", "Garden bed three", "Garden bed four"], do: TodoStore.create_todo(%{title: t})
Process.sleep(1500)
AppReset.click_todo!("Water the plants")
Process.sleep(800)
AppReset.view().selected_uuid == AppReset.todo!("Water the plants").uuid
