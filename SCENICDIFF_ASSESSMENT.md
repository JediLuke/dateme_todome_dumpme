# ScenicDiff Assessment

Initialized 2026-08-15. Rendering-pattern friction is logged here as it occurs.

* 2026-08-15 — Root graph full rebuilds recreate dialog text-field component processes on each ViewStore form publication; stable keyed reconciliation would preserve caret/focus automatically.
* 2026-08-15 — Process-backed TodoCards are required because VerticalList silently selects a static draw path whenever draw/2 exists, coupling rendering optimization to input behavior.

## Judgement after pass 2

The pass-1 entries above are kept as they were written; two of them have since
been overtaken. Process-backed cards were not in fact required — they were a
misreading of `VerticalList`, which TodoMe no longer uses at all — and the
dialog's caret loss was not inherent to the pattern but to putting the draft
in a store.

What pass 2 establishes is that quillex's pattern **works**, and what it
costs. Applied correctly it fixed every rendering defect: a whole typed title
reaches the create dialog, the script count is stable across typing and
cancelling, and a cold boot logs no component crashes. Nothing about that
needed a new rendering layer.

The cost is roughly 120 lines of manual identity management, and it is the
same 120 lines in every application that adopts the pattern: a `layer_set/1`
whose only job is deciding whether z-order is at stake, an `update_or_create`
path per layer, a `handle_put({:update_frame, _})` clause in every component,
a size-changed guard inside each of those clauses so a move does not recreate
children, and `put_child` plumbing to keep widget values in sync without a
rebuild. Every one of those is reconciliation, written by hand, per component.

Two further costs are structural rather than incidental. Any state that must
survive a rebuild has to be pushed down into the component that owns it — a
good discipline, but it is the renderer's limitation that forces it, not the
domain. And "which layers exist" becomes a value the application has to
compute and get right; getting it slightly wrong (putting `selected_uuid` in
it, as `PLAN_PASS2.md` originally did) is invisible until components start
dying mid-initialisation.

ScenicDiff attacks exactly this: if every render rebuilds the graph and
reconciliation is name-stable, components survive *and* z-order is correct by
construction, and none of the five mechanisms above needs to exist.

Recommendation, unchanged in direction and now much better evidenced: adopt it
family-wide, not per-app, and try it first on the layer where the manual work
was densest — the root layer stack, not the modals. The retained stores and
the semantic action line are orthogonal to the renderer and should not change.

Two Scenic traps found in pass 2 are worth recording here even though no
renderer would fix them, because they cost more debugging time than the
reconciliation did: a widget's position comes from the parent's `translate`
while its layout comes from the frame's size, so a pinned frame silently draws
at the origin; and a button theme missing `:focus` raises only when it renders.
Both argue for typed widget props rather than maps, which is a different piece
of work from reconciliation.

## Postscript: where the pattern landed

The end state is that **nothing is created or destroyed except on a
list ↔ kanban switch**. Getting there meant making the details pane and all
three overlays permanent layers that render empty graphs when idle, and
teaching the tools bar to resize its background rather than rebuild.

That is worth stating plainly, because it is the pattern's logical conclusion:
under a renderer with no reconciliation, the way to stop destroying components
is to stop having a variable set of them. Every layer exists all the time and
decides for itself whether to draw. It works — zero component crashes across a
full spex run and a cold boot against 1,986 TidBits — but the application is
now carrying the renderer's job. A keyed renderer would let the layer set
follow the state, which is how it reads in the store, instead of being flattened
so the renderer can cope.

