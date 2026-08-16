# ScenicDiff Assessment

Initialized 2026-08-15. Rendering-pattern friction is logged here as it occurs.

* 2026-08-15 — Root graph full rebuilds recreate dialog text-field component processes on each ViewStore form publication; stable keyed reconciliation would preserve caret/focus automatically.
* 2026-08-15 — Process-backed TodoCards are required because VerticalList silently selects a static draw path whenever draw/2 exists, coupling rendering optimization to input behavior.

The RootScene pattern centralizes z-order correctly, but every layout-significant view snapshot demands explicit deletion and reconstruction of named layers. ScenicDiff-style keyed reconciliation would dissolve most of that bookkeeping and preserve unaffected pane/component processes while retaining the same store line.

The dialog is the clearest reconciliation win: form publications can recreate text fields and lose caret/focus even though their semantic identity has not changed. A keyed diff could update error text and values without restarting the editor. Keeping the draft component-local limits damage but is manual identity management.

VerticalList's `draw/2` feature test makes an optimization choice alter behavior: the static path removes the process that owns clicks. ScenicDiff would not automatically fix that API ambiguity, but a declarative keyed component model would make process identity explicit rather than inferred from an exported function.

Judgement: adopt ScenicDiff experimentally for modal and root-layer reconciliation before using it family-wide. The retained stores and semantic action line already provide the right state model; a keyed renderer would remove meaningful Scenic lifecycle work without changing domain ownership. Keep process-vs-static list semantics explicit regardless of renderer.
* 2026-08-16 — Checkpoint A produced a concrete instance of the churn cost: booting against a memex that needed a migration logged `Scene exited or crashed before it was done initializing. reason: :shutdown, module: ScenicWidgets.SpareParts.LukesDropDown`. Two store publications landing within milliseconds of the first render deleted and rebuilt the tools layer while a dropdown was still initialising. Nothing was wrong with the dropdown; the renderizer simply had no way to say "this layer did not change". Under a keyed renderer the component would have been matched and left alone. P1.1 fixes it by narrowing what counts as a layout change, which is the manual version of the same idea.

