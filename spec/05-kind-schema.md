# 05 — The Kind schema (schema-lite v2)

Stratum 1 — kernel. This document is the normative meta-schema for
KindDefinitions: what a Kind may declare, what a conformant admission gate
must enforce, and what it must refuse. It is the detail behind
[02 §"The Kind definition"](02-kinds-and-admission.md) and the amended
admission pipeline.

Every keyword here is enforced. **Nothing a KindDefinition may declare is
accepted-but-ignored** — a definition that says something the gate does not
act on is a lie the record would carry forever, so it is denied instead.

> **Implementation status** (non-normative; the protocol is not a progress
> report, but a reader deserves to know what is running). The reference
> kernel implements §0–§7, §9, §10, §11 and §12: the pipeline, typed refs,
> the `resolve` stage and its resolution manifest, **§5's `CasObject` and
> `CasExpired` with `PUT /cas`, the reference index and the retention
> sweeper**, deep hydration of all three address forms, the verifier's
> offline re-derivation of every manifest entry, and **§7's commit
> protocol** — the capture of everything `resolve` and `authorize` read,
> re-checked under the append lock, with retry from `resolve`,
> `contended` after a configured budget, and `halted` after a post-record
> substrate failure until replay. What §4 says about a `sameAnchor` head
> and a `kind`-ref `generation` is therefore true at the seq the event
> lands at, not only at the moment `resolve` looked.
>
> §8 (the PolicyShape path grammar and the evaluation record) is
> implemented by an extension rather than by the kernel — the reference
> one is the gateway API group's Cedar engine — and its first
> **kernel-derived object**, the policy evaluation record, is the first
> member of §5's class. That class is now carried by the record: an
> engine reports `derivedObjects` on its policy metadata, the gate copies
> the list onto the event payload, and a verifier re-derives the export
> manifest's list as the union over the payloads. Half of what
> `derivedObjects` claims is therefore falsifiable offline — that the
> export declares exactly what the chain declares, and that the objects
> are present — while the other half, *that the bytes were written inside
> that admission*, remains a producer claim and a verifier says so.
> Conformance is measured against §12's vectors, not against this note.

## 0. Two predicates, used everywhere

```
exists(obj, f)   := obj has own key f and obj[f] != null
nonEmpty(v)      := v != "" and v != {} and v != []   (null is never nonEmpty)
```

`required`, `exactlyOne`, `requires.then`, and `{present: f}` use **exists**.
Emptiness is governed only by `nonEmpty` (§3) and by `type`. `[]`, `{}`, `""`
are values, not absences. An explicit `null` on a declared property is
not-exists: it fails `required`, does not count for `exactlyOne`/`present`,
and is not type-checked (it is treated as the key being absent).

## 1. KindDefinition, top level

| key | required | meaning |
|---|---|---|
| `group`, `kind`, `version` | yes | identity. A second definition with the same identity is denied unless byte-identical (canonical encoding). |
| `substrate` | yes | `artifact` \| `event` \| `resource` |
| `naming` | yes | §2 |
| `schema` | yes | §3 |
| `epistemicScope` | no | `{claims: [string+], doesNotClaim: [string+]}`. Absent → modest default, flagged `scopeDefaulted`. **Malformed** (present but not that shape) → the KindDefinition is denied. |
| `description` | no | string; newlines allowed; carried by the Kind's serialized form, the export, and the verifier. |
| `predicates` | yes | array, may be `[]` (exists, not nonEmpty). Semantics: [04](04-evidence-and-disclosure.md). |
| `signatures` | no | `1` \| `2`, default `1` (spec 011 §4). How many signatures an admission of this Kind carries. Two is a **countersigned** act — a Badge the subject accepts, a Succession the successor proves possession for. Keyids need not be distinct. |
| `requiresAuthority` | no | `true` only (spec 011 §4). Every admission of this Kind carries non-empty `authority`; an act citing none is denied `validateStructure: authority required`. A `false` would be a declaration that changes nothing, and §1 admits no such keyword. |

**Envelope fields at admission** (not in `spec`, recorded beside it on the
payload, the store entry, and the receipt): `derivedFrom` (optional,
`bytes:sha256:…` of the natural-language document the definition was derived
from). It is never an input to naming or `specAddress`, so the authored file
is the admitted bytes.

Undeclared top-level keys, undeclared schema keywords, and illegal
combinations **deny the KindDefinition at `validateStructure`**:

- `items` unless `type` is exactly `"array"` — a union containing `"array"`
  passes arrays whole, so `items` beside one would be accepted-but-ignored;
- `ref` without `"ref"` in `type`, and `"ref"` in `type` without a `ref`;
- `pattern` without `"string"` in `type`; `minimum`/`maximum` without
  `"integer"` in `type` — on the wrong type each is a pure no-op, and a
  keyword the gate cannot act on is a lie the record would carry forever;
- a name in `required`/`nonEmpty`/`exactlyOne`/`requires` that is not a
  declared property, and an empty `exactlyOne` group;
- a regex that does not compile, or that uses a construct outside the RE2
  subset: backreferences `\1`–`\9`, lookaround `(?=` `(?!` `(?<=` `(?<!`,
  atomic groups, possessive quantifiers, recursion (§3);
- `sameAnchor` anywhere but on a property named `supersedes` whose declared
  event Kind is the enclosing Kind, or naming an anchor field that is not a
  declared property (§4);
- spec 011 §3's additions: `matchesSigner` on a non-string, not 1 or 2, or
  greater than the Kind's `signatures`; `derives.keyIdOf` naming a
  non-`keyBytes` property or sitting on a non-string; `keyBytes` on a
  non-object, or whose `properties` are not exactly `algorithm` and `bytes`,
  or whose `algorithm` enum is outside the algorithm registry; `ordered`
  with a non-pair, a duplicate, an undeclared or a non-string field; empty
  or undeclared groups in `atMostOne`/`exactlyOne`/`requires.then`;
  `requires.then: []`; a `requires.when` `envelope` other than `"authority"`
  or a non-boolean `present`; `signatures` not 1 or 2; `sameActor` on
  anything but an event refdecl or not `true`; an `event` refdecl list that
  is empty, malformed or duplicated; `readmitBy` on `content` or `path`;
  `admitBy` with a value other than `nodeKey`; `requiresAuthority` not
  `true`.

Every defect in a KindDefinition, and every naming, re-admission or envelope
defect on any admission, denies at `validateStructure`. A KindDefinition's
own check above fires **before, and instead of,** the meta-Kind's nested
schema check, so exactly one message is produced rather than two accounts of
one defect.

## 2. Naming modes

Rendered names match `[A-Za-z0-9._:@*-]+(/[A-Za-z0-9._:@*-]+)*` (full match),
≤ 255 bytes; `*` is legal so the fallback shape `cedar.*` can be named.
Braces are not name characters, so a `derived` template has no escape
syntax. A name may contain `/`, so a resource API path is split **from the
left into `group/version/Kind` plus the remainder as the name**.

| mode | who names | create | readmit (same name) |
|---|---|---|---|
| `content` | kernel | name = canonical hash of the caller's spec, `sha256:<hex>`. Caller-supplied name → denied. | events: a new event, no store entry to change. artifacts/resources: **idempotent** — a byte-identical spec is a new event and the store entry is unchanged; a different spec cannot share the name. |
| `path` | kernel | name = `{group}/{version}/{kind}` from the spec (the meta-Kind's own mode). A caller-supplied name must equal it or the admission is denied. | **deny** unless byte-identical (§1). |
| `literal` | schema | `{mode: "literal", value: "active"}`; any other name → denied. | **supersede**: any authenticated actor, subject to policy. The new entry carries its own `admissionEvent` and `supersedes` (the displaced entry's `admissionEvent`); the displaced entry is retained, stamped `supersededBy` (the new `eventRef`), and readable through a superseded index. Unbounded retention of displaced entries is an open question, named as one. |
| `derived` | kernel | `{mode: "derived", derive: "<template>"}`. Template = literal text plus `{field}` where `field` is a declared top-level `string` property; no operators, no escapes; an undeclared or non-string field → the KindDefinition is denied. A caller-supplied name must equal the rendered name or the admission is denied. | **supersede** as `literal`. |
| `server` | kernel | caller name must be absent; the payload's `target.name` is **omitted** at record; name = the admission event's hash rendered `event:sha256:<hex>`; the store entry and replay both derive it from the event, never from the payload. A caller name that matches no entry is denied with the replace rule's reason. | **replace**: the caller submits the existing server name; denied unless `actor.id` equals the actor of record on the entry — a kernel integrity rule, not a policy decision, so it fires at `validateStructure`, before policy, and the receipt carries no policy block. The entry keeps its name and records the supersession as under `literal`. |
| `caller` | caller | free name; an absent name is the canonical hash of the spec. | supersede as `literal`. |

Spec 011 §4 adds two optional keys to the `naming` block:

- **`admitBy: "nodeKey"`** — only the node key may *create* an instance of
  this Kind (`validateStructure: admitBy`). The node key is §0's: the
  terminal successor of the key that signed event 1, so a deployment that
  has rotated its key keeps the ability to admit its own records.
- **`readmitBy: "actorOfRecord" | "actorOfRecordOrSuccessor" | "nodeKey" |
  "none"`** — **overrides the mode's readmit column** above
  (`validateStructure: readmitBy: <value>`). Illegal on `content` and
  `path`: a `content` name *is* its spec, so a re-admission of the same name
  is the same document; a `path` name is settled by §1's duplicate rule and
  §11's transition. `actorOfRecordOrSuccessor` is §0's `matches(a, b, s)` —
  the recorded actor, or a key it was succeeded by, in that direction only.

## 3. `schema`

> **Spec 011 §3 additions.** Property keywords: `matchesSigner: 1 | 2` (a
> string equal to signer N's keyid, 1-based); `derives: {keyIdOf: <field>}`
> (a string equal to the key id of a sibling `keyBytes` property);
> `keyBytes: true` (an object with exactly `algorithm` and `bytes`, both
> required, closed, `algorithm` an enum inside the registry, `bytes`
> decoding to that algorithm's key length). Schema keywords:
> `ordered: [[a, b]…]` (two distinct declared string properties; both
> present → `a` strictly before `b` as instants, compared as UTC after
> normalization; either missing or null is vacuous; unparseable →
> `ordered: unparseable <field>`) and `atMostOne: [[field…]…]` (at most one
> member of each group exists). `requires.then` accepts a nested group
> (`[[field…]…]`), meaning *at least one of the group*, and `requires.when`
> accepts `{envelope: "authority", present: <bool>}`, which reads the **act**
> rather than the document. `validateConstraints` asks the keywords in a
> fixed order — `required, nonEmpty, keyBytes, enum, pattern,
> minimum/maximum, derives, matchesSigner, ordered, exactlyOne, atMostOne,
> requires` — and **the first failing keyword names the reason**, so two
> conformant kernels refuse the same instance for the same stated cause.
>
> §4's `event` refdecl additionally accepts a **Kind list** and a
> `sameActor: true`, which requires `matches(target.actor, submitter, s)` at
> `resolve` (`resolve: sameActor`). See [06-identity.md](06-identity.md).

```
schema := { required: [field…],            // exists
            nonEmpty?: [field…],           // nonEmpty, evaluated only when the field exists
            properties: { field: prop … },
            exactlyOne?: [[field, field…]…],   // exactly one member exists per group
            requires?: [ { when: cond, then: [field…] } … ],
            additionalProperties: false }  // required in v2; undeclared keys denied
prop   := { type: T | [T, T…],              // non-empty, duplicate-free union; "ref" may not appear in a union
            enum?: [scalar…], pattern?: regex,             // pattern: RE2 subset (§1); "string" must be in type
            minimum?: integer, maximum?: integer,          // "integer" must be in type
            items?: prop,                                  // required when type is exactly "array"; a union containing "array" passes arrays whole
            properties?: {…}, required?: […], additionalProperties?: false,   // when "object"
            values?: prop,                                 // when "object": every value matches; vacuously true on {}
            ref?: refdecl }                                // required when type == "ref"
T      := "string" | "integer" | "boolean" | "object" | "array" | "ref"
cond   := { field: name, equals: scalar } | { present: name }
```

- `properties` and `values` on one object prop are conjunctive.
- `pattern`: the RE2 subset of §1, UTF-8, **full match** of the whole string
  (`^…$` implied); on a non-string value: no-op. Reference implementation:
  a PCRE engine compiling `\A(?:<pattern>)\z` with Unicode properties
  enabled. PCRE accepts more than RE2, which is why the constructs RE2 does
  not have are refused at KindDefinition admission: a pattern that means one
  thing on one conformant gate and nothing on another would be a
  disagreement neither gate could report. A union value that is not a string
  is not matched.
- No JSON float anywhere in a spec, at any depth, declared or not:
  validation error.
- An object whose only key is `$ref` is a **ref value**; it is admissible
  only where `"ref"` is the declared type. A `$ref` key anywhere else →
  validation error. A ref value with any other key → validation error.
- Limits (denied above): depth 16, array length 4096, properties 256, regex
  1 KiB, spec 1 MiB.

## 4. Refs

```
refdecl := { kind: "g/v/K" }                                   // value = the target's API path g/v/K/name
         | { event: "g/v/K", outcome?: "admitted"|"any", sameAnchor?: field }   // value = event:sha256:<hex>
         | { bytes: true, json?: prop, retention?: "public-record" }            // value = bytes:sha256:<hex>; json = the prop the decoded bytes must match
```

`<hex>` is exactly 64 lowercase hex digits. `substrate` is not declared
(derivable from the target Kind).

| class | value | `resolve` checks | manifest entry adds |
|---|---|---|---|
| `kind` | `g/v/K/name` | the path's `g/v/K` equals the declared kind; an admitted instance with that name exists on the store (admitted = a granted admission whose substrate write succeeded; a logged post-record failure does not count until replay) | `specAddress`, `admissionEvent` (the entry's `eventRef`), `generation` (the entry's admission seq) |
| `event` | `event:sha256:<hex>` | an admission event on this chain with that hash (existence), whose outcome matches the facet (default `admitted`; `any` also admits `admission.denied`) — checked separately so the reason is legible; its payload present in the CAS (**missing payload → denied at `resolve`**, reason `targetPayload: missing`); the payload's `target.{group,version,kind}` equals the declared `g/v/K` in all three segments. "Lower seq" is not a resolve check — an unappended event has no hash to cite — it is a verifier check against the recorded `seq` | `seq`, `outcome`, `targetKind`; with `sameAnchor`: `anchorField`, `head` |
| `bytes` | `bytes:sha256:<hex>` | a `core.r5e.io/v1/CasObject` admission with that address exists (§5), or the object is a kernel-derived one; the address is **not** any event's `payload` address nor any admitted `specAddress` (the partition is a property of the act, checked here via §5's reference index and by the verifier) | `size`, `casObjectEvent` (that admission's `event:` ref, or `null` beside `derived: true` for a kernel-derived object), `retention` when the declaration carries it |

`sameAnchor` (legal only on a property named `supersedes` whose declared
event Kind is the enclosing Kind): the canonical encoding of the named anchor
field in the submitting spec equals that in the target's spec; both must
exist; the target's actor of record equals the submitter's `actor.id`; the
target is the **current head** for `(kind, anchor)` — heads are computed over
admitted events only. `resolve` records the observed head; `record`
re-checks it (§7).

**Pipeline** (amending [02 §Admission](02-kinds-and-admission.md)):
`authenticate → validateStructure → resolve → authorize → validateConstraints
→ record → admit`. `validateStructure` = Kind lookup, `type`, ref wrapper
form, `additionalProperties`, no-float, limits. `resolve` = pure lookups, no
writes; failure = denial at stage `resolve` naming the JSON pointer, the
declared target, and what was found. `validateConstraints` = `required`,
`nonEmpty`, `enum`, `pattern`, `minimum`/`maximum`, `exactlyOne`, `requires`.
An unknown Kind is denied at `validateStructure`.

**Resolution manifest** (`resolvedRefs`): an array sorted by pointer in
**byte order** (so `/a/10` precedes `/a/2`), canonically encoded, one entry
per ref *location* — array members individually; a location matched by both
`properties` and `values` yields one entry, the named property's; the same
value at different locations yields one entry each:

```
{ "path": "/toolCalls/0",                  // RFC 6901 pointer into spec
  "class": "kind"|"event"|"bytes",
  "value": "<the ref string as submitted>",
  … class-specific keys from the table above … }
```

A `sameAnchor` entry adds two more: `anchorField`, the property the anchor
was read from, and `head`, the observed head as `event:sha256:<hex>` — the
snapshot §7's `record` re-checks under the append lock. The head is
necessarily the entry's own `value` on a manifest that was admitted, and it
is recorded anyway: what `record` compares against must be on the record,
not recomputed from it.

It is a sibling of `spec` on the event payload and on the store entry;
replay copies it from the payload (it trusts the record; an offline verifier
re-derives it). It is never an input to naming or `specAddress`.

## 5. Raw bytes: `core.r5e.io/v1/CasObject`

Two core event Kinds, naming `content`, admitted through the full pipeline
like everything else:

- `CasObject` — schema `{required: [address, size, class], properties: {address: {type: string, pattern: "bytes:sha256:[0-9a-f]{64}"}, size: {type: integer, minimum: 0}, class: {type: string, enum: [raw]}, mediaType: {type: string}}, additionalProperties: false}`.
  `PUT /cas` = "admit a CasObject": the kernel hashes the body, builds the
  spec itself (the caller supplies only optional `mediaType`), runs the
  pipeline, and on grant writes the bytes as the `admit` step and returns the
  receipt plus `{address, size}`. The bytes are written **only** on a granted
  admission. Body ≤ the deployment's ceiling: over it the request is an
  HTTP refusal *before* the gate (413, no admission, no receipt), so it is
  pinned by HTTP tests rather than by a conformance vector — a vector
  submits admissions, and this is the absence of one.

  A `CasObject` admission whose address already coincides with an event
  payload address or an admitted `specAddress` is **denied at
  `validateConstraints`**. §4's partition is a property of the *act*, and
  enforcing it only where a ref cites an address would leave the other
  end open: admit one side onto the other, then cite it. The address is
  the hash of the body, so reaching this denial means bytes identical to
  a canonical payload or an admitted spec were submitted as raw content,
  which is a claim rather than a collision.
- `CasExpired` — schema `{required: [address], properties: {address: {type: string, pattern: "bytes:sha256:[0-9a-f]{64}"}}, additionalProperties: false}`,
  actor `system:retention`, admitted by the sweeper through the pipeline.
  "Unreferenced" = the address is cited by **no** admitted spec, no
  resolution manifest (admitted **or** denied — a refused request's
  manifest is a citation, so bytes a denial names are pinned), no event
  payload address, and no admitted `specAddress`; the kernel keeps a
  reference index over all four, keyed on the bare `sha256:<hex>` so the
  partition question is one lookup. A `CasObject`'s or `CasExpired`'s own
  `address` field is the **record of the object, not a citation of it**,
  and is excluded from the scan: counting it would make every object
  permanently unexpirable and this rule unreachable. When an address has
  several `CasObject` admissions — re-putting bytes already present is a
  fresh admission under `content` naming — a citation names the **first**,
  because that is the act the object's existence is owed to. The bytes
  are removed by the `admit` step of the granted admission and by
  nothing else, so an object that is gone has an event on the chain saying
  who removed it, when, and on what claim. Both Kinds are materialized as
  `core/cas-object.v1.json` and `core/cas-expired.v1.json`, and are seeded
  at bootstrap through admission like the meta-Kind; a log that predates
  them admits them at its next boot as ordinary seed admissions, which is
  how new vocabulary is meant to arrive.

`retention: "public-record"` on a bytes ref: a `CasExpired` for an address
cited by such a ref is denied at `validateConstraints`; a verifier reports a
missing public-record object as a finding, not a gap, and reports a
`CasExpired` at a **higher** seq than a public-record citation as a
finding too — an expiry that *precedes* the citation was legal at every
step and is not one.

A KindDefinition's envelope `derivedFrom` (§1) is a `bytes:` citation and
must be backed like any other: checked at `resolve`, against the same
question the `bytes` ref class asks — a `CasObject` admission put those
bytes on the record, or the kernel derived them. Bytes present in a
deployment are not bytes admitted, in the envelope as in the spec.

**Kernel-derived objects**: a policy evaluation record (§8) is produced
*inside* an admission and cannot be its own admission — admitting it would
need a policy decision, which is the thing it is a record of. The engine
writes it during `authorize` and registers it in the reference index as
`derived`.

Registering it there is not enough, because the index is a **view of the
chain** and a class that lives only in memory is a fact the chain does not
carry: a node that restarts and replays rebuilds the view from the log, and
an export taken afterwards would list none of the derived objects while
every receipt citing one stayed on the record. So the class is put on the
record. The policy metadata may carry **`derivedObjects: [address…]`** — an
additive key of the policy contract, like `generations` (§7) — and the gate
copies that list **verbatim** onto the event payload as `derivedObjects`,
beside `policy`, and onto the receipt (§9). The reference index reads it
back from every payload, live and at replay, and the export manifest's
`derivedObjects` is the **union over the payloads**.

Denials carry it too: a refused decision's evaluation record is the
evidence for the refusal, and an object a denial cites with no account of
who wrote it is the gap this section exists to close.

The gate checks the **form** of each entry — a well-formed
`bytes:sha256:<hex>` string — and nothing more; a malformed entry is a
malformed policy answer and denies the admission at `authorize`. Whether
the bytes are really there is not the gate's question: it does not
second-guess what an engine wrote. It is a verifier's question, and a
verifier answers it — the manifest must equal the union over the payloads,
naming any address the two disagree on, and every object a payload declares
derived must be present in the bundle. What remains a producer claim is
only that those bytes were written *inside* that admission, and a verifier
says so. The reference-count rule treats a derived object as referenced.

## 6. Address forms and layout

| form | means | store | export | `?resolution=deep` |
|---|---|---|---|---|
| `sha256:<hex>` | an admitted spec or an event payload (kernel-written) | `cas/<2>/<62>` | swept when cited | fetched as a CAS blob |
| `event:sha256:<hex>` | an event hash | the log | nothing to copy; the payload is swept with the event | the event envelope plus its decoded payload |
| `bytes:sha256:<hex>` | a raw object admitted as `CasObject` | same tree, same layout; the partition is the act (§4) | swept when cited (the export sweep matches `sha256:` and `bytes:` string values, bare or inside `$ref`; a payload's `target.name` is a name, not a citation, and is not swept; admitted spec objects are derivable from the inline spec and are not swept) | the bytes as a JSON value when `json` is declared, otherwise `{size, base64}` plus `mediaType` when a `CasObject` admission recorded one |
| `g/v/K/name` (kind ref) | a resource by path | store key | the entry is on the log | the stored entry plus lineage |

## 7. Commit

`authorize` runs optimistically (no lock): an engine may be slow or remote,
and has no business holding up the chain. What makes that safe is that
everything the pipeline **read** is captured, and re-checked under the
append lock at `record`, immediately before the event is written:

| captured | read by | compared against |
|---|---|---|
| the policy bundle/shape **generations** the engine read | `authorize`, reported by the engine as `generations` on its decision metadata: a map of `g/v/K/name` to the admission seq it read that resource at | the store entry's admission seq now |
| every `kind`-ref `generation` in the resolution manifest | `resolve` | the same |
| every `sameAnchor` **head** | `resolve` | the head over admitted events for `(kind, anchor)` now |

A generation is an admission seq — the position of the act that put the
entry where it is — so "this moved" means "something was admitted in
between", which is the only kind of change a chain can have. An engine
that reports no generations has said it read nothing that can move, and
its decision is committed without a generation check; a gate never infers
what an engine read.

Any mismatch appends **nothing** and retries from `resolve` — not from
`authenticate`: identity and shape were settled from the request alone
and cannot have changed. The retried pass re-resolves, asks the policy
again, and re-checks the constraints, so the citations a receipt carries
are true at the seq the receipt was written at rather than at the moment
the request arrived. After N retries (a deployment setting) the admission
is denied at stage `record` with reason `contended`, naming what moved.
That denial is itself recorded — a refusal caused by contention is still
an act — and carries no captured generations, so it appends
unconditionally and cannot in turn be contended.

`record` and `admit` are on the same side of the lock: the event is
written to the log first and the substrate second (the order the legible
gap needs), with no other admission able to observe the substrate in
between. Without that, "the generation I read has not moved" would be a
claim about derived state that is behind the chain by an unbounded
amount.

A post-record substrate failure halts admission on the node: every later
granted admission is denied at stage `record` with reason `halted`, and
recorded as such, until replay completes. The caller of the admission
that failed receives the failure, not a receipt — the act is on the chain
and a denial receipt would contradict the record. Denials keep being
recorded while halted; refusing to admit is not refusing to answer. This
is the legible-gap rule made operational: the gap is legible by
construction — the record says an admission was granted and the substrate
has no entry for it — and a node that kept admitting on top of a gap it
knows about would be converting a legible gap into an illegible one.

All per node; multi-node is out of scope and stated.

## 8. PolicyShape path grammar and the evaluation record

```
path     := "spec" ("." name)+
          | hopProp ".spec" ("." name)+       // one hop through any property declared { event: … }
          | bytesProp ".json" ("." name)*     // one dereference of a property declared { bytes: true, json: … }; ≤ 64 KiB; typed against that json schema
          | "@" envField
name     := [A-Za-z_][A-Za-z0-9_]*
envField := "actor.id" | "actor.identity" | "actor.authorityRefs" | "actor.authorityRoots"
          | "kind" | "group" | "version" | "name"
literal  := a JSON string in double quotes
```

- A path may **terminate** at a property declared `object` without
  `properties` (passed whole) but may not descend into it; descending is
  denied at shape admission. Arrays are passed whole; no indexing.
- `resourceId` must resolve to a string (denied at shape admission
  otherwise); context values may be any JSON value. `actor.authorityRefs`
  and `actor.authorityRoots` are **lists**, so they are admissible in
  `context` and never in `resourceId`.
- **`actor.keyFingerprint` is removed** (spec/06 §11, KS-7): it named a
  fingerprint the actor asserted about itself, so a shape reading it
  decided on a claim rather than on a proof. The three that replace it are
  the kernel's own answers, settled before `authorize` runs and recorded on
  the receipt: `actor.identity` is `"signed"` or `"unsigned"` (legacy
  chains), `actor.authorityRefs` is the sorted cited refs (`[]` when the
  actor acted as itself, never absent), and `actor.authorityRoots` is the
  sorted root actors of those chains. A shape citing the removed field is
  refused by the **policy engine** at `authorize` with a reason naming it
  as an unknown envelope field — **not** by the kernel at
  `validateStructure`: the envelope grammar belongs to the engine, and the
  kernel does not interpret a `PolicyShape`'s paths. The consequence is
  worth stating rather than leaving to be discovered: on a deployment
  running no engine, or one that does not implement this grammar, such a
  shape is **admitted**, and `stale-shape` is the only signal there is.
  The verifier's not-checked block says so on any bundle carrying a
  `PolicyShape`. A shape already **admitted** on a pre-011 chain cannot be
  un-admitted either way, and the verifier reports `stale-shape` against
  it. That finding is over the five
  path-valued slots — `action`, `resourceType`, `resourceId`, and each
  `context` entry's `path` — so a `description` explaining the removal is
  documentation and not a use of it.
- Absent-optional terminal → key dropped, unless `whenAbsent: deny`. Absent
  intermediate on the `spec` branch → same rule. Unfetchable hop target →
  fail closed.
- A `*` shape may use only `@` fields and literals. Precedence: Kind-specific
  over `<engine>.*`.
- **Path or literal**: a string matching one of the four productions is a
  path; anything else is a literal; a string wrapped in double quotes is a
  literal even when it would parse as a path. There is no other
  declaration, so a shape's author reads a slot the way the engine does.
- **`@name` on a `server`-named Kind is absent at `authorize`** — the name
  *is* the admission event's hash (§2), which does not exist until the
  event is appended. `resourceId` has no `whenAbsent`, so a shape reading
  `@name` fails closed on every instance of such a Kind. The `<engine>.*`
  fallback shape therefore uses `@kind` for `resourceId`.
- **When nothing was handed to the engine** — an unfetchable hop, an
  absent required slot, a missing policy source — no evaluation record is
  written, the receipt carries `evaluation: null` and `decision: "error"`,
  and a `note` names what could not be read. Writing a record with empty
  `requestBytes` would assert an evaluation that did not occur.
- `resolution` records only **path-valued** slots, one entry per distinct
  path, sorted by path. A literal is not a resolution: nothing was read.
- `PolicyShape` naming: `derived`, `derive: "{engine}.{kind}"` where `kind`
  is the target's API path or `*` → `cedar.gateway.r5e.io/v1alpha1/ToolCall`,
  `cedar.*` (slashes are legal names, §2).

**PolicyEvaluationRecord**, canonical JSON, kernel-derived object, closed
schema:

```
{ format: "r5e.policy-evaluation/1",
  engine: string, engineBuild: bytes-address,
  kindDefinition: sha256-address,          // the target Kind's admitted specAddress
  bundle: sha256-address, source: bytes-address, shape: sha256-address | null,
  requestBytes: base64,                    // the exact bytes handed to the engine
  entitiesBytes: base64,
  resolution: [ { path: string, value: any | "absent" } … ]   // sorted by path
  decision: "allow"|"deny"|"error", matched: [string…],       // matched sorted
  resolvedAuthority: [ … ] }        // spec/06 §5's block, whole, in the request's order
```

`resolvedAuthority` (spec/06 §11, KS-7) is the thirteenth key: every
authority the actor cited, with its chain of links to the root, exactly as
the kernel derived it and recorded it on the payload. It is in the record
because the record's whole promise is that the bytes in it are the question
the engine was asked, and the actor's standing is part of that question the
moment a shape can read `@actor.authorityRoots`. `[]` when the actor acted
as itself — a fact, not an absence.

Invariant (verifier): `engine`, `engineBuild`, `bundle`, `source`, `shape`,
`decision`, `matched` equal the receipt's policy block byte for byte.
When that block carries `upstreamPolicy`, the invariant and evidence-presence
checks also apply independently to the upstream block and its own evaluation
record, recursively (spec/07 §4.7.1).

A composing layer that stops on an upstream refusal records `evaluated: false`
and `reason: "upstreamRefused"`, copies the upstream decision, and nests the
unchanged upstream block under `upstreamPolicy`. Its own `bundle` and
`evaluation` are null and `matched` is empty: it did not evaluate a local
policy. Its `bundleRef` may identify the layer's policy slot without claiming
that a bundle was read. The wrapper retains the upstream generations and
derived objects. A null-bundle denial with these markers is examinable only
when each intervening wrapper records the same denial and the nested chain
ends in an intact policy object and a consistent evaluation record. Missing
or inconsistent nested evidence remains a finding; the marker alone is not
proof of a denying rule.


**Engine build descriptor** (raw bytes, admitted as a `CasObject` by the
operator once per build):

```
{ format: "r5e.engine-build/1", engine: "cedar", crate: "cedar-policy", crateVersion: "4.9.1",
  cargoLockSha256: "<64 hex>", nifSha256: "<64 hex>", module: "<the module implementing the engine binding>",
  moduleSha256: "<64 hex of the module's compiled bytes>", platform: "<target triple>" }
```

The three `sha256` fields are **bare hex**, not addresses: they measure
local files — a lockfile, a shared object, a compiled module — which are
not objects on any chain and have no address form.

Equal descriptor addresses mean the same engine bytes on the same platform;
nothing more is claimed.

## 9. Receipt

> **Spec 011 §1.** The receipt additionally carries `identity`, `signers`,
> `resolvedAuthority`, `depth` (on Endorsement and Badge admissions), and
> `recorded` — `false` on the two refusals that are not acts (a malformed
> envelope, a signature that does not verify), which carry no `event`,
> `eventRef`, `seq` or `name` because there is no record to point at.

`name`, `specAddress` (landed), `eventRef`, `resolvedRefs`, `derivedFrom`
(when supplied), `derivedObjects` (when the engine reported any — §5), and
`policy`: the engine's own keys plus the ones this contract documents —
`engine`, `decision`, `bundle`, `bundleRef`, `matched`, `generations` (§7)
and `derivedObjects` (§5). A conformant verifier checks that every address
in the policy block resolves, and the §8 equality invariant.

## 10. Verifier

`refs:` — per class: count; every manifest entry re-derived from the bundle
and checked against the **declaration** read from the exported
KindDefinition's schema at the entry's pointer (a Kind absent from the
bundle leaves that check unmade, and the line says so); event refs at a
lower seq than the citing event; `bytes:` addresses backed by a `CasObject`
admission at a lower seq — or listed under the export's `derivedObjects` —
and coinciding with no payload or spec address; a `$ref` in an **admitted**
spec with no manifest entry is a finding (a denial's spec may legitimately
hold unresolved refs). Address predicates in a verifier are three:
`valid_address?` (any of the three forms), `object_address?` (`sha256:` or
`bytes:` — fetchable), `event_address?`.

`cas:` — on any chain carrying raw objects: how many were admitted, how many
expired, how many are kernel-derived, and that every object in the bundle's
CAS is accounted for by something on the chain (an event payload, an
admitted spec, a `CasObject` admission, or a declared kernel-derived
object). An object present and accounted for by none of those is a finding;
so is a `CasExpired` for an address a `retention: "public-record"` ref
cites, and so is a missing public-record object — a finding, not a gap.

`derivedObjects:` the export manifest's list must **equal the union of the
payloads' own `derivedObjects`** (§5), and a mismatch is a finding naming
the addresses the two disagree on — in either direction. An export that
lists more has declared an object no act on this chain accounts for; an
export that lists fewer has lost the class, which is what a node that
registered them only in memory produced after a restart. Every object a
payload declares derived must also be **present in the bundle**: such an
object has no `CasObject` admission to recover it from. A derived object
that nothing on the chain cites — no policy `evaluation`, no manifest
entry, no admitted spec, no payload's `derivedObjects` — is a finding too.
Beyond that, `derivedObjects` is invariant-consistent per §8.

`policy:` every address in every policy block present. `kinds:` `naming`,
`description`, `derivedFrom` printed. `claims:` counts
`CasObject`/`CasExpired` admissions as admissions (they are).

## 11. The replacement meta-Kind

> **Spec 011 §4/§10.** The transition is signed by **the node key** (there
> is no `system:bootstrap` principal), the payload carries
> `transition: "spec-011"`, and the seeding order is an explicit manifest,
> `priv/kinds/order.json`, rather than filename order. Every core seed whose
> bytes changed under spec 011 takes the same same-identity transition — the
> meta-Kind v2 → v3 and `CasExpired` v1 → v2.

The `core.r5e.io/v1/KindDefinition` this document requires has naming `path`
and substrate `resource` — the pre-v2 meta-Kind said `artifact`, and the
change is part of the transition; its `schema` declares `naming`,
`description`, `predicates`, `epistemicScope`, the `substrate` enum, and
`schema` as an open object whose contents §3 governs at the gate, not at the
meta-Kind. The reference kernel materializes it at
`r5e-kernel/priv/kinds/kind-definition.json`.

Transition: the gate admits it as a supersession of the v1 meta-Kind under
naming `path`. The two definitions are byte-different, which §1's duplicate
rule denies, so the act carries a `transition` **declaration** on its
payload — actor `system:bootstrap`, reason `schema-lite-v2 migration` — and
a conformant verifier prints it as one. The declaration is what makes the
act legible, not what makes it permitted: it is recorded on the chain like
every other admission, and a reader who disagrees with it can see exactly
what was superseded, by whom, and under what stated reason. Pinners of the old address see a boot notice, not a failure, because
`naming` is a new constraint they never pinned. A definition replayed from a
log that predates v2 carries no `naming`; it is loaded as
`{mode: "caller"}`, flagged legacy, and never denied — a record is not
retroactively invalid because the rules grew.

## 12. Conformance vectors

Conformance to this document is measured by vectors, not by prose: for every
keyword in §3–§4 and every naming mode, an admitted instance and a denied
instance with the expected stage and reason; the seeds of a real API group as
admitted KindDefinitions; the meta-Kind transition. Each vector names its
Kind, its instance, and the expected outcome — `admitted`, or `denied` at a
named stage with a named reason. **Two implementations agree iff they agree
on every vector.**

The reference set produced with this document lives in the reference kernel
at `r5e-kernel/test/vectors/`, with its file format documented beside it.
