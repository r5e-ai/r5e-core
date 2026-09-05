# 06 — Identity

> Stratum 1 — protocol. Published from spec 011's contract (r4.2), which
> the r5e kernel enforces and `recurse-verify` re-derives. The sections
> keep the contract's numbering so a reader can move between this text,
> the conformance vectors (`r5e-kernel/test/vectors/identity/**`) and the
> implementation without a translation table.
>
> What this document is *for*: a key is an identity, a name is a claim,
> and authority is something an act exercises rather than something a key
> possesses. Everything below is machinery in service of those three
> sentences — and of the one the Charter cares about most, which is that a
> reader who trusts nobody can still check what happened.

## Identity in this revision

The actor of record is a key. Endorsement, Badge, Succession and Revocation relate keys to keys; a Principal is a key's own account of itself. This is deliberate for r1 and it is not the whole design. The next revision introduces the *self*: a person, organisation, or agent that holds keys. A self's existence may be public. A person's keys are their own to disclose, per relationship; what an organisation must disclose is set at the boundary and by law, and the more power a self exercises, the more legible it is. A deployment that adds its own person or account type should treat it as an endorsement of a self, not as the self, so that it survives the deployment. Open items this revision states rather than solves: continuity after key loss or death, the subject's consent to endorsements written about its key, the free-form `scope` field as an aggregation surface, and non-recognition as an unaddressed form of exclusion.

The self revision is intended to be the first change to this protocol proposed, reviewed and admitted through r5e itself, on the public chain.

## What is normative here

Sections 0-2 and 5-10 below are normative and are reproduced from the
contract without change. Sections 3, 4, 11 and 12 of the contract are
**amendments to `05-kind-schema.md`** and are published there instead:

| contract section | published in |
|---|---|
| §3 (KS-3, the schema keywords) | `05-kind-schema.md` §3 |
| §4 (KS-4, top-level keys and naming) | `05-kind-schema.md` §1, §2, §11 |
| §11 (KS-7, envelope fields) | `05-kind-schema.md` §8 |
| §12 (KS-10) | `02-kinds-and-admission.md`, `03-identity-and-delegation.md` |

## 0. Registry, predicates, the succession relation

- **Algorithm registry** (v1): `ed25519` → tag `"ed25519"`, public key 32 bytes, signature 64 bytes, profile §7. Every `keyBytes.algorithm` enum must be a subset; new algorithms arrive by a new Kind version.
- **uvarint** = unsigned LEB128. **Key id**: `key:<alg>:sha256:<64 lowercase hex>`, hex = sha256(`uvarint(len(tag)) || tag || publicKeyBytes`).
- **Instant**: RFC 3339, mandatory offset, seconds required, fractional ≤ 9 digits, no `:60`; compared as UTC instants after normalization.
- **base64**: standard alphabet, padded, canonical (zero trailing bits, length ≡ 0 mod 4).
- **Signer N** := `signatures[N-1]` (1-based everywhere: `matchesSigner`, `payload.actor == signer 1`).
- **Node key** := the terminal successor of the key that signed event 1 (by admitted, unrevoked Successions).
- **Succession relation** at seq s: edges from admitted, unrevoked (as of s) `Succession` events at seq < s. Admission keeps it a set of disjoint simple paths: `resolve: succession slot taken` (predecessor already has an outgoing edge), `resolve: successor already succeeded` (successor already has an incoming edge), `resolve: self succession`, `resolve: succession cycle` (the successor is an ancestor of the predecessor). `head(k, s)` = terminal node of k's path; `pred*(k, s)` = k's ancestors. Revoking a Succession removes the edge from the Revocation's seq onward: **both endpoints' slots reopen**; authority stops flowing across it; the verifier prints `contested-succession` when a predecessor has a revoked edge and a later one.
- **`matches(a, b, s)`** := `a == b` or `a ∈ pred*(b, s)` — read "a is b or an ancestor of b". Used as: issuance `matches(parent.subject, actor, s)`; authority `matches(entry.subject, actor, s)`; `sameActor`: `matches(target.actor, submitter, s)`; `readmitBy: actorOfRecordOrSuccessor`: `matches(entry.actor, submitter, s)`; revocation validity: `matches(target.actor, revoker, R.seq)`. Consequence, stated: a successor may revoke its own Succession (it is the predecessor's successor); the record shows it and the slot reopens.

## 1. The request object, the envelope, the transport, the record

**Request object** — canonical JSON (§8) with exactly these eight keys present (a nullable one carries `null`); a missing, extra, or mistyped key is a form error (`authenticate: malformed envelope`, unrecorded, §2):

```
{ "origin": "sha256:<64 hex>", "actor": "<key id>",
  "target": { "group": g, "version": v, "kind": K, "name": <string | null> },
  "specAddress": "sha256:<64 hex>", "derivedFrom": "bytes:sha256:<64 hex>" | null,
  "authority": [ "event:sha256:<64 hex>", … ],     // no duplicates, ≤ 16
  "nonce": "<base64 of 16 bytes>", "expires": "<instant>" }
```

**Envelope**: `{ "payloadType": "application/vnd.r5e.admission-request+json;v=1", "payload": "<base64 of the request bytes>", "signatures": [ { "keyid", "sig" }, … ], "publicKeys": [ { "keyid", "algorithm", "bytes" }, … ] }`; 1 or 2 signatures; each `keyid` has exactly one `publicKeys` entry and equals `keyId(bytes)`. Keyids need not be distinct: the only two-signature Kinds are Badge, where issuer = subject is a self-issued Badge, and Succession, where one key is denied at `resolve: self succession`. (r4.1: the vacuous `duplicate signer` check was removed.) Signature = ed25519 over DSSE PAE(payloadType, payload bytes).

**Transport**: `POST /apis/:g/:v/:K` body `{ "envelope", "spec", "name"? }`; the route must equal the signed `target.{g,v,K}` and the body `name` the signed `target.name` (absent ⇔ null) — else `validateStructure: target mismatch`. `PUT /cas`: header `x-r5e-request` = base64(envelope JSON), ≤ 8 KiB; body = raw bytes; the CasObject spec is built by `R5e.CAS.admit/3` as `{address, size, class: "raw", mediaType?}` where `mediaType` = `String.trim/1` of the `content-type` header value, omitted when the header is absent; the signed `specAddress` must equal `spec_address` of the built spec; the signed target must be `{core.r5e.io, v1, CasObject, null}`.

**Recorded on the payload** (kernel-written, closed list): `actor: {id, algorithm, publicKey}` (signer 1), `signers: [<key id>…]`, `signed: <the complete envelope, verbatim, incl. publicKeys>`, `origin`, `identity: "signed"`, `submittedTarget` (the signed target verbatim), `target` (effective, after naming; `server` creates omit `name` here as spec/05 §2 requires), `authority` (verbatim), `resolvedAuthority` (§5), `nonce`, `expires`; on event 1 and on a legacy transition additionally `random` (base64 of 32 bytes) and, on a transition, `transition: "spec-011"`; on Endorsement/Badge admissions additionally `depth` (integer, kernel-derived: 0 for a root, parent's depth + 1 otherwise). Events admitted before this contract carry **no** `identity` field; the verifier renders them `unsigned`. The receipt (spec/05 §9) additionally carries `identity`, `signers`, `resolvedAuthority`, and `depth`. **Projection invariant** (verifier): the decoded request's fields equal the recorded `origin`, `actor.id`, `submittedTarget`, `spec_address(payload.spec)`, `derivedFrom`, `authority`, `nonce`, `expires`, and the effective `target` equals `submittedTarget` with the kernel's naming applied. Every signer's signature is verified with the recorded `publicKeys`.

## 2. The pipeline

`authenticate`: envelope form incl. the request-object form (`malformed envelope`); every signature verifies under §7 (`signature invalid`) — **these two refusals are unattributable, are not acts, are not recorded, and claim nothing**; then, in order, each a **recorded denial** at stage `authenticate` (the signer is known; spec/02 "requests are acts" holds — amended by one sentence: *an unattributable request is not an act*): `payload.actor != signer 1` → `actor mismatch`; then `(signer 1, nonce)` is **claimed atomically** — if already claimed → `nonce replayed` (recorded; the earlier claim stands), otherwise the claim stands through every later outcome, denials included; `origin` ≠ this chain's → `wrong origin`; `expires` ≤ now − 300 s or > now + 24 h → `expired` / `expires too far`. `validateStructure`: Kind lookup; `signatures` count equals the Kind's (`signature count`);  `spec address mismatch`; `target mismatch`; naming incl. `admitBy`/`readmitBy` (§4); `requiresAuthority` (§4); base checks. `resolve` (§5). `authorize`. `validateConstraints` in this order: `required, nonEmpty, keyBytes, enum, pattern, minimum/maximum, derives, matchesSigner, ordered, exactlyOne, atMostOne, requires` — the first failing keyword names the reason. `record` (§6). `admit`.

## 5. KS-5 — refs, authority, the walk

- `refdecl.event` accepts a Kind list. `sameActor: true`: `matches(target.actor, submitter, s)` at `resolve` (`resolve: sameActor`; s = head + 1 in the kernel; the citing event's seq in the verifier).
- **`authority`**: each entry → an admitted Endorsement or Badge with `matches(entry.subject, actor, s)` (`resolve: authority subject`) and `effective(entry, s, current)` (`resolve: authority ineffective: <reason>`); the act's Kind ∈ ⋂ cited `kinds` (`resolve: kind outside authority`). Empty `authority` = the actor acts as itself; no Kind test. Authority mode is a property of the act; there is no class of badge keys.
- **Issuance** (admitting an Endorsement/Badge with `parent`): all at `resolve`: `parent ∈ authority` (`resolve: parent not exercised`); `matches(parent.subject, actor, s)` (`resolve: parent subject`); `parent.mayIssue` (`resolve: parent may not issue`); `kinds ⊆ parent.kinds` (`resolve: kinds exceed parent`); `term(E) ⊆ term(parent)` where `term(e) = [e.notBefore, e.notAfter]` (`resolve: term exceeds parent`); `parent.depth + 1 ≤ 16` (`resolve: depth exceeded`); `effective(parent, s)` (`resolve: authority ineffective: <reason>`). `kinds` normal form: deduplicated, sorted; if `*` is present the list is exactly `["*"]`; `⊆` with `*` as top.
- **`resolvedAuthority`** (payload sibling of `resolvedRefs`): array in `authority` order; entry `{ "index", "value", "chain": [ link… ] }` where `chain[0]` is the cited event and each `link` is exactly `{ "value", "kind": "<g/v/K>", "seq", "actor", "subject", "role": <string|null>, "scope": <object|null>, "kinds", "mayIssue", "notBefore", "notAfter", "parent": <ref|null>, "depth" }` up to the root. Policy receives it whole and needs no fetch; the verifier re-derives every link from the bundle and compares.
- **The walk** — one recurrence; `ts(s)` = the timestamp the kernel will write for s (now) in the kernel, the recorded `ts` of event s in the verifier:

```
effective(E, s, seen) -> (bool, reason, root):
  1. E ∈ seen                                        → (false, "cycle", nil)            // defensive; unreachable
  2. e = event(E); not (admitted ∧ e.seq < s ∧ e.kind ∈ {Endorsement, Badge})     → (false, "not an authority event", nil)
  3. ∃ Revocation R: R.seq < s ∧ R.revokes == E ∧ matches(e.actor, R.actor, R.seq) → (false, "revoked at " + R.seq, nil)
  4. not (e.notBefore ≤ ts(s) ≤ e.notAfter)          → (false, "out of term", nil)
  5. e.parent == null                                → (true, "root " + e.actor, e.actor)
  6. p = event(e.parent)
  7. not matches(p.subject, e.actor, e.seq)          → (false, "parent subject", nil)
     not p.mayIssue                                  → (false, "parent may not issue", nil)
     not e.kinds ⊆ p.kinds                           → (false, "kinds exceed parent", nil)
     not term(e) ⊆ term(p)                           → (false, "term exceeds parent", nil)
  8. (ok, why, root) = effective(e.parent, s, seen ∪ {E})   → if not ok: (false, "parent: " + why, nil)
  9. (true, "chain to root " + root, root)
```
Reason precedence is the numbering; `R.seq` renders as a bare integer. Clause 7 re-checks immutable facts that issuance already enforced; it can fail only on a forged event and exists so the verifier needs no separate rule. The kernel evaluates `effective(entry, head+1, ∅)` at `resolve` and, under the lock, again at `record` with the `ts` it is about to write; a `record`-time failure is reported with §6's strings (`record: authority revoked at <revocation seq>`, `record: authority out of term`), which supersede the walk's own string. Memo key `(E, s)`. The verifier evaluates cited authority on **granted** admissions only; on denied events it checks signatures and copied-field projection (`origin`, `submittedTarget`, `derivedFrom`, `authority`, `nonce`, `expires`); signed actor claims and sidecar spec/effective-target mismatches are disclosed as rejected input rather than attributed to the signer (spec/07 §4.6.1a), and `T`, `A`, `C` (§9) count granted admissions only.

## 6. KS-6 — commit captures

Under the append lock at `record`: policy, kind-ref, and anchor generations (spec/05 §7); the **succession-graph version** (incremented by every admitted Succession and every Revocation of one) → mismatch retries from `resolve` (`contended` after the budget); the **revocation state of every event the walk visited** for every cited authority → a new Revocation → `record: authority revoked at <revocation seq>` (terminal, recorded); every visited term re-checked against the `ts` about to be written → `record: authority out of term` (terminal, recorded); `expires` re-checked against now → `record: expired` (terminal, recorded). Retry never re-runs `authenticate`; the nonce claim stands. Nonce index entries may be pruned once `expires` + 300 s has passed.

## 7. Ed25519 profile

RFC 8032 verification; reject: non-canonical public-key encoding (y ≥ p) or a small-order point (the eight canonical small-order points — identity, the order-2 point, two of order 4, four of order 8 — as listed in libsodium's ed25519 blacklist table; the kernel slice copies them into the vector file with that citation); `S ≥ L`; lengths ≠ 32/64. Reference: `:crypto.verify(:eddsa, …)` behind explicit pre-checks.

## 8. KS-2 — canonical encoding (normative; prose wins)

Objects: keys sorted by UTF-8 byte order; duplicate keys in raw input → error. Separators `,` `:` only. Strings: `"`→`\"`, `\`→`\\`, U+0000–U+001F → `\u00xx` lowercase six-character form only; `/` never escaped (`\/` in input decodes to `/`); U+007F and above raw UTF-8. Integers: decimal, optional `-`, no leading zeros, **`-0` is not canonical** → error; floats/exponents → error. `true`/`false`/`null`. The reference `RecurseVerify.Canonical` is brought to this rule in the kernel slice. Fixtures: the raw-input cases in the vectors file, which the kernel slice extends to cover every rule in this section (incl. control-character short forms `\n`/`\t`, which the current reference emits and this rule forbids).

## 9. KS-9 — verifier lines, findings, trust

- Counting: `T` = admission events; `S` = those with `identity: signed` whose every signature verifies; `U` = payloads without `identity` (legacy; the only definition); `C` = distinct `(citing event, authority entry)` pairs; `A` = admissions with non-empty `authority`; `R` = chains whose root actor is a pin admitting the act; `X` = chains failing the walk; `P` = keys with a self profile; `B` = distinct keys that have cited a Badge; `H` = keys in `B` with no self profile whose every signed act cites a Badge, **regardless of the declared `subjectKind`** (the issuer must not hold the switch for the check that watches issuers); also printed: `badge-only keys by declared kind: person …, agent …, org …, instrument …, service …, mixed …` so the composition of `H` is visible. Every collection sorted by (seq, key id); findings by (seq, code).
- Lines: `signatures: S of T admissions signed and verified with the keys on their payloads; U legacy unsigned` · `endorsements: C chains cited across A admissions; R resolved to a pinned root; X cut (first at seq n by <ref>)` · `identities: P keys with self profiles; B keys acting under badges; H keys acting only under badges with no self profile; badge-only keys by declared kind: …; deployment declaration: commons=<bool> by <key> at seq n | none; reader posture: <house|commons>`.
- **Posture is the reader's**: `--posture house|commons` is **required** whenever the bundle contains an admitted Badge instance (the Badge Kind alone does not trigger it; no default; the verifier exits 2 without it); `badge-only-person` fires under `commons` when `H > 0`; the deployment's declaration is printed beside it and decides nothing.
- Codes: `signature`, `projection`, `authority-subject`, `authority-ineffective`, `revocation-actor`, `kind-outside-authority`, `stale-shape`, `contested-succession`, `badge-only-person`.
- Trust file (closed): `[{ "key", "label"?, "kinds"?: [g/v/K…], "notBefore"?, "notAfter"? }]`; `--trust key[=label]` = one entry; duplicate keys → exit 2; a pin admits a chain iff the root actor `== key`, the act's Kind ∈ `kinds` (absent = any), and the citing event's `ts` is within the pin's term; pins never follow succession (`root succeeded at seq n by <key>; not trusted unless pinned`).
- Not-checked: **added** "endorsement and badge terms are compared against timestamps this deployment wrote; sequence order is proven, wall-clock validity is not"; the two legacy identity not-checked lines ("admissions are not signed…absence does not establish whether these records predate signatures or omitted them", "actor fingerprints are asserted…") print only when `U > 0`; the checkpoint-key line reads "self-declared" unless a pin equals the node key.
- Golden reports (three) are **deliverables of the kernel slice**, produced by the implementation and reviewed; none exists yet, and this contract does not pretend otherwise.

## 10. Bootstrap (fresh chain) and the legacy transition; the fold

Before event 1: `nodeKey`, `retentionKey`; `random` (32 bytes); `origin = sha256(uvarint(32) || random || uvarint(32) || nodePublicKey)`. Seeding follows `priv/kinds/order.json` (an ordered list of seed filenames); every bootstrap request is signed by `nodeKey`, `authority: []`, fresh nonce, `expires` = now + 1 h:

| seq | act | notes |
|---|---|---|
| 1 | KindDefinition v3 | payload carries `origin`, `random` |
| 2 | CasExpired Kind (republished: `requiresAuthority: true`) | |
| 3 | CasObject Kind | |
| 4–9 | Principal, Endorsement, Badge, Succession, Revocation, Deployment Kinds | |
| 10 | `Endorsement{subject: retentionKey, subjectKey, role: "retention", kinds: ["core.r5e.io/v1/CasExpired"], mayIssue: false, notBefore: now, notAfter: now + 10y}` | signer 1 = nodeKey |

Events 1–10 are acts under §12's amended sentence (they are attributable), and they precede the Charter's "first act is to admit this charter": a charter admission needs a Kind to be admitted under, so bootstrap admits the vocabulary first. This is a stated exception to the Charter's sentence, not a re-reading of "act"; the charter remains the first act of governance, as on the genesis chain. **Legacy chain**: at the first boot under this contract the kernel generates `random`/`origin` and `retentionKey`, admits v3 as the same-identity transition (signed by the node key; payload `origin`, `random`, `transition: "spec-011"`), then, by the same same-identity transition rule, **every core seed whose bytes changed under this contract** (CasExpired v2), then the missing seeds in manifest order, then the retention Endorsement of event 10; earlier events carry no `identity` field; an unsigned request on a chain with an origin is `malformed envelope`. Renewal of any role Endorsement is a new Endorsement admitted before the old one's `notAfter`; the sweeper and the fold cite the newest effective one. **The fold**: at its first boot it generates `foldKey`; the node key admits `Endorsement{subject: foldKey, role: "fold", kinds: ["*"], mayIssue: true, …}` (the kernel slice adds `R5e.Bootstrap.endorse_role/3` for co-located extensions); every fold admission is signed by `foldKey` with `authority: [that Endorsement]`; `system:recurse-fold` is retired.
