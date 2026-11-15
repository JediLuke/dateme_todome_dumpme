# Search bar & subtasks — design proposal

Drafted 2026-08-30, from the request: a Datadog-like query bar in place of
(or beside) the preset dropdowns, and a subtask system that answers "how, in
the context of the memex — linked tidbits, a `subtask_of:xyz` label, or
meta?"

---

## 1. The query bar

### What Datadog-like means here

One text field that speaks a small facet language, with suggestions at every
step. Free text searches titles and descriptions (what the current search
does); `facet:value` tokens narrow structurally; tokens combine as AND.

    tag:home status:in_progress priority:<=3 due:<7d water the

    ┌──────────────────────────────────────────────────────────────┐
    │ [tag:home ×] [status:in_progress ×] [due:<7d ×] water the▂   │
    └──────────────────────────────────────────────────────────────┘
      ┌─────────────────────┐
      │ tag:                │   ← typing a bare word offers facets…
      │ status:             │
      │ priority:           │
      │ due: / planned:     │
      │ has: / is:          │
      └─────────────────────┘
      ┌─────────────────────┐
      │ status:in_progress  │   ← …and after the colon, values, narrowed
      │ status:blocked      │     exactly like the tags field on New TODO
      └─────────────────────┘

Committed tokens render as chips (click to remove — the tag-field pattern we
already ship). The suggestion machinery *is* the tags-field machinery,
generalised: click in → offers, type → narrows, enter/click → chip.

### Facet vocabulary, v1

| Facet | Values | Compiles to |
|---|---|---|
| `tag:` | live tag vocabulary | `all(tagged:)` semantics over `all` |
| `status:` | the status vocabulary + `untriaged` | status filter |
| `priority:` | `1`, `<=3`, `>=8`, `none` | int_priority comparisons |
| `due:` / `planned:` | `today`, `<7d`, `<2026-09-15`, `overdue`, `none` | the existing date predicates |
| `has:` | `due`, `planned`, `description`, `subtasks` | presence checks |
| `is:` | `open`, `done`, `blocked`, `overdue` | sugar over status/date |
| bare text | — | today's title+description search |

### Architecture

- **`Core.QueryLang`** — pure: `parse/1` (string → token list, malformed
  token = plain text, never an error) and `compile/1` (tokens → predicate).
  Unit-tested to death; the GUI never interprets a token.
- The bar replaces `search_field`'s plain string with a token list in the
  `TodoStore` snapshot; `Core.Query` applies compiled tokens after the
  preset filter. Presets stay: choosing "Overdue" *writes `is:overdue` into
  the bar* — presets become visible, editable queries, which teaches the
  language for free.
- The board and calendar ignore the bar exactly as they ignore search today
  (`board derives from all`).

### Open forks (asked below)

Whether presets keep their dropdown or collapse into the bar; whether the
bar occupies the full top row.

---

## 2. Subtasks

### The three candidate spellings, honestly

| | Typed link (`kind: "subtask_of"`) | Tag `subtask_of:<uuid>` | Meta `parent_uuid` |
|---|---|---|---|
| Canonical for the graph | **yes** — the links table exists for this | no — a uuid in a tag is a hack | no — invisible to link tooling |
| Other clients see it | yes (links/backlinks UIs, `graph_walk`) | only if they parse the convention | only if they read the key |
| Children-of-X query | parent's **backlinks** filtered by kind | `all(tagged:)` | scan `all` for the key |
| Cost today | memelex's `hydrate/1` **drops `kind`** on load (`wiki_sqlite.ex:219-227` maps links to `%{uuid, title}` only) — needs a small upstream patch | none | none |
| Single-parent enforced | no (a set) | encoded, one tag = one parent | yes, one key |

The `kind` column was the reason PR-STRUCT-01 called subtasks "storable
today" — but writing it is only half-plumbed: the sync path stores `kind`
(`wiki_sqlite.ex:818`), and hydration throws it away. Whatever we choose,
that's worth patching upstream regardless — typed links are useless to every
client until reads carry the type.

### Recommendation: the loose-coupling answer — link **and** meta

The constellation's date system already settled this pattern: no single
spelling is canonical; producers write every spelling they can, consumers
read them all. Applied here:

- **Write both** when making X a subtask of Y:
  - a link X → Y with `kind: "subtask_of"` (the graph-native truth; Y's
    backlinks are its children; merlinex's link UI shows the relationship
    today, just untyped)
  - `meta["parent_uuid"] = Y.uuid` (the cheap spelling: any client that can
    read meta can walk child → parent with zero link plumbing)
- **Read meta first** in TodoMe: `TodoStore` holds `all` in memory, so
  children-of-Y is a single scan — the same shape as the board grouping.
  No dependency on the hydration patch to ship v1; the patch upgrades the
  ecosystem, not this feature.
- Single parent in v1 (meta key enforces it); the link layer already
  permits a future many-parent world without migration.

### UI, v1

**Details pane** gains a Subtasks section (where flamelex drew its
placeholder tile for four years):

    Subtasks                                    2 of 4 done
    ☑ Buy the paint
    ☐ Sand the frame          ← click opens it; checkbox completes it
    ☐ Mask the windows
    + add a subtask…          ← inline field, enter creates + links

**Cards** show a `2/4` progress pill when a TODO has children.

**List placement** is a real fork (asked below): indent children under their
visible parent, or keep the top level parents-only with children reached
through the pane.

**Completion semantics**, v1: independent. Completing the parent does not
cascade; completing the last child does not auto-complete the parent (the
pill turning `4/4` is the nudge). Cascade rules are a later decision, not a
storage question.

**Query bar tie-in**: `has:subtasks`, `is:subtask`, `parent:<title>` come
free once both features exist.

### Deliberately deferred

Arbitrary-depth nesting (v1 renders one level; storage supports any depth),
drag-to-reparent on the kanban, cycle detection beyond "a TODO cannot parent
itself or its ancestor" (checked at write).

---

## Decisions — 2026-08-30

1. **Subtask storage: link + meta, both.** The loose-coupling bargain again.
2. **List shape: flat, badge only.** Children stay ordinary rows in the flat
   list, sorted normally, wearing `↳ <parent>`; parents wear the `n/m` pill.
   No indentation machinery, no collapse state, list geometry untouched.
3. **Bar layout: presets fill the bar.** Choosing a preset writes its query
   into the bar as editable text; the sort dropdown is untouched.

Implementation phasing: v1 ships the language, live filtering, and the
suggestion popup (the tags-field machinery); chip *visuals* inside the bar
are explicitly v2 polish — the tokens read fine as text.
