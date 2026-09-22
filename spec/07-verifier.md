# 07 — The verifier

> Stratum 1 — protocol. This document is the **normative definition of
> `recurse-verify`**: the bundle it reads, every check it makes, and every
> byte it prints. Two verifiers conform iff, given the same bundle and the
> same reader-supplied arguments, they write the same bytes to standard
> output and exit with the same status.
>
> From this document on, **the spec wins.** No line of a report may be
> produced by a rule that is not written here; a line the reference emits
> and this document does not describe is a defect in one of the two, and
> the fix is to bring them together rather than to leave the reader
> guessing which is authoritative. The reference implementation is
> `r5e-core/verifier/` (Apache-2.0); the executable definition is
> `r5e-core/conformance/`.
>
> **What this document is for.** A trust system you cannot check is dead
> on arrival, and a checker only one implementation exists of is a
> checker nobody can check. Everything below exists so that a stranger
> holding this file and the conformance kit — no Elixir, no repository
> access, no conversation with us — can write a verifier in any language
> whose output is byte-identical to ours, and can then read a chain we
> wrote without believing anything we say about it.

## Contents

| § | |
|---|---|
| [1](#1-the-bundle) | The bundle: layout and every file's schema |
| [2](#2-primitives) | Canonical JSON, addresses, key ids, ed25519, DSSE, instants, Merkle (in full), reading and spelling values |
| [3](#3-the-run-and-the-shape-of-a-report) | The run, the four blocks, the header line |
| [4](#4-the-checks-in-execution-order) | Every check, in order: inputs, algorithm, line template, findings |
| [5](#5-counting) | `T/S/U/C/A/R/X/P/B/H`, granted-only, sort orders, `mixed` |
| [6](#6-findings-codes-generation-order-sort) | Finding codes, generation order, the sort |
| [7](#7-the-not-checked-block) | Every line, and the condition it prints under |
| [8](#8-the-epistemic-scope-of-kinds-involved) | Which Kinds, in what order, rendered how |
| [9](#9-command-line-exit-codes-trust) | Flags, the trust file, exit codes, error texts |
| [10](#10-what-a-conformant-verifier-must-not-do) | The refusals, and the doctrine of the output |
| [11](#11-conformance) | What the kit proves, and what it does not |
| — | [Revisions](#revisions) |

Sections 0–2 and 5–10 of `06-identity.md` and §§4–5 and §§8–10 of
`05-kind-schema.md` are the *substantive* rules this document turns into
output. Where a rule is restated here it is restated in full, so that no
byte of a report requires another document to reproduce. Where the two
disagree, this document governs the **output** and the other governs the
**meaning**; a disagreement is a defect to be reported.

---

## 1. The bundle

A bundle is a **directory**. Nothing outside it is read, no socket is
opened, and no file outside it is written.

```
<bundle>/
  log.jsonl        the chain, one JSON object per line
  manifest.json    the checkpoint, the signing key, the derived-object list
  cas/<aa>/<rest>  content-addressed objects, sharded 2/62
  kinds/*.json     the admitted KindDefinitions, one file each
```

`log.jsonl` is the only **required** file: a directory without one is not
a bundle and the run is refused (§9). Everything else may be absent, and
its absence is reported rather than assumed away.

**Members are read without following links.** Every path component
below the bundle root — the member itself, `cas/`, a shard, `kinds/` —
is looked at with an `lstat`-style check before anything is read, and a
symbolic link anywhere on the way makes the member **absent**. Links are
never followed, inside the bundle or out of it, so where one points is
not a question this tool asks. A member that exists but cannot be read
is absent too. Absent takes the template each section already has: the
log → the `no log.jsonl` refusal (§9.4); the manifest → `no readable
manifest.json` (§4.2); a CAS object → not intact (§1.2), which for a
payload is the gap of §4.4; a Kind file → not read (§1.3). This is the
simpler rule, chosen over "resolve the link and check containment" on
purpose: no canonicalisation, no race between the check and the read,
and nothing for two implementations to disagree about. The bundle path
itself, `--prior` and `--trust-file` are the reader's own paths and are
opened as given.

### 1.1 `log.jsonl` — the event record

UTF-8 text. Split on `\n`; **empty segments are discarded** (so a
trailing newline, a leading one, and a blank line in the middle are all
equivalent). Each remaining segment is parsed as JSON:

* on success **with a JSON object**, the decoded object is the event;
* on parse failure or any non-object JSON value (including `null`, arrays,
  numbers, strings and booleans), the event is taken to be `{"seq": null, "malformed": "<the
  longest prefix of the segment's first 80 bytes that is valid
  UTF-8>"}` — a placeholder that carries no `hash`, no
  `prev` and no `payload`, so every check that wanted one reports its
  absence rather than skipping the line.

  **Bytes, not characters**, and the count is observable: the placeholder
  is an ordinary map, so §4.1 recomputes a hash over it, and the hash
  goes into a finding. "80 of what" is therefore a rule and not a
  diagnostic detail. One sentence covers every segment: take its first
  80 bytes (all of them when there are fewer) and keep the longest
  prefix of those that is valid UTF-8. A segment of 80 valid bytes is
  taken whole; an 81-byte one whose 80th byte opens a two-byte character
  loses that byte; a segment carrying a byte that was never UTF-8 stops
  there — `41 ff 42 0a` becomes `"A"`, not `"AB"` and not the raw bytes.

  The split is on `\n` and **nothing else**, so a file with CRLF line
  endings leaves a `\r` at the end of every segment. JSON treats it as
  whitespace after the value, so such a log parses, hashes and verifies
  exactly as the same log with LF endings does; a `\r` on a segment that
  is *not* JSON is part of the 80 bytes like any other byte.

  **Nesting is bounded.** A segment whose JSON nesting depth exceeds
  **512** is a parse failure and takes the placeholder path above. The
  event object itself is depth 1, so a value inside 512 nested arrays
  or objects parses and one inside 513 does not. An implementation
  enforces the bound itself — a pre-scan, or a parser it configured —
  and never by relying on whatever its JSON library happens to do at
  some depth: a limit an implementation did not choose is a limit two
  implementations will not share. A kernel enforces the same bound at
  admission (spec/02), so no admitted event ever reaches it; the bound
  is here for the bundle somebody assembled.

An event a kernel wrote has exactly these six members:

| key | type | |
|---|---|---|
| `seq` | integer | 1-based, contiguous |
| `ts` | string | §2.5 instant; the position's timestamp — what a term is compared against |
| `kind` | string | `admission.granted` or `admission.denied` |
| `payload` | string | `sha256:<64 lowercase hex>` — the event payload's address in `cas/` |
| `prev` | string | the previous event's `hash`; on event 1, `sha256:` followed by 64 `0` |
| `hash` | string | `sha256:` of the canonical encoding (§2.1) of this object **with `hash` removed** |

The verifier reads `seq`, `ts`, `payload`, `prev` and `hash`. It does
**not** read `kind`: whether an event granted or denied is read off the
payload's `outcome`, because that is the field every other check reads
and two sources for one fact is one source too many. `kind` is
nonetheless inside the hash, so altering it breaks the chain.

### 1.2 `cas/` — the objects

`cas/<first 2 hex of the address>/<remaining 62>`. Two address forms name
objects in this tree and both live at the same path:

* `sha256:<hex>` — an event payload or an admitted spec (kernel-written);
* `bytes:sha256:<hex>` — raw bytes a `CasObject` admission put on the
  record.

The **partition between them is the act, not the bytes** (`05` §4): the
same 32 bytes cannot legitimately be both. A third form, `event:sha256:<hex>`,
names a position on the log and never a file.

An object is *intact* at an address iff the file exists at that path and
`sha256` of its bytes, rendered `sha256:<64 lowercase hex>`, equals the
address with any `bytes:` or `event:` prefix stripped.

Directory entries under `cas/` that do not match `^[0-9a-f]{2}$` at the
shard level, or `^[0-9a-f]{62}$` at the leaf level, are **not objects**
and are left alone. They are not reported: a directory that is not an
address is not a mystery about the chain.

### 1.3 `kinds/*.json` — the admitted Kind definitions

One JSON object per file. Files are read in **sorted path order** (byte
order over the whole path, which for one directory is byte order over the
filename); a file that is not JSON is skipped silently — the block below
says what it found, not what it hoped to find. The reference exporter
names each file `<group>_<version>_<Kind>.json`, but nothing reads the
name: the identity comes from inside.

Keys this document uses:

| key | used for |
|---|---|
| `group`, `version`, `kind` | the Kind's identity, and the index key `<group>/<version>/<kind>` |
| `schema` | the ref declarations, walked by RFC 6901 pointer (§4.9) |
| `epistemicScope` | `claims` and `doesNotClaim`, printed (§8) |
| `scopeDefaulted` | prints the defaulted flag (§8) |
| `naming` | `mode`, and `value` or `derive`, printed (§8) |
| `description` | printed (§8) |
| `derivedFrom` | printed (§8) |

Other keys a KindDefinition carries (`substrate`, `predicates`,
`signatures`, `requiresAuthority`) are not read by this document.

### 1.4 `manifest.json`

A JSON object. **Three members are read and no others:**

| key | shape | read for |
|---|---|---|
| `checkpoint` | see §1.5 | the signed tree head |
| `signer.publicKey` | base64 of 32 raw ed25519 public-key bytes | verifying the checkpoint, and deriving the node key id (§7) |
| `derivedObjects` | array of object addresses | the kernel-derived class (§4.10) |

A manifest that is missing, unreadable, or not JSON leaves all three
absent; each check says so in its own words rather than in a shared one.
`derivedObjects` absent, or present and not an array, is the empty list.

Everything else a reference exporter writes — `exportedAt`, `events`,
`objects`, `missingObjects`, `kinds`, `signer.keyId`,
`signer.algorithm`, `checkpoint.keyId` — is a **producer's summary of its
own bundle**, and this verifier ignores all of it. That is deliberate:
every one of those numbers is re-derivable from the bundle, and a check
against a producer's summary of a fact is not a check of the fact.

### 1.5 The checkpoint and the STH

`manifest.checkpoint` is dispatched on its shape, in this order:

1. an object carrying **both** `envelope` and `checkpoint` → the signed
   checkpoint (below);
2. otherwise an object carrying `root` → the legacy placeholder, a
   finding;
3. otherwise → a finding;
4. an unreadable manifest → a different finding.

The **envelope** is a DSSE envelope (§2.4):

```
{ "payloadType": "application/vnd.r5e.checkpoint+json",
  "payload":     "<base64 of the claim's canonical encoding>",
  "signatures":  [ { "keyid": "<sha256:hex>", "sig": "<base64>" }, … ] }
```

Only `signatures[0]` is verified. The **claim** — both the object under
`manifest.checkpoint.checkpoint` and the JSON the envelope's payload
decodes to — is an STH:

```
{ "treeSize":   <integer>,       // the number of leaves attested
  "merkleRoot": "<64 hex>",      // bare hex, no "sha256:" prefix
  "chainHead":  "sha256:<hex>",  // the last event's hash
  "ts":         "<instant>" }    // not read
```

A pre-Merkle claim carrying `root` (and optionally `seq`) instead of
`treeSize`/`merkleRoot` is recognised and degraded honestly (§4.2).

Note the **two key-id conventions**, both live, and told apart on
purpose:

* the *checkpoint* `keyid` is `sha256:<hex of sha256(raw public key
  bytes)>` — an older convention, predating §2.3, and it is what
  `check_key_id` compares against;
* a *key id* in the identity sense is `key:<alg>:sha256:<hex>` (§2.3),
  and it is what the reader pins with `--trust` and what the node-key
  line in §7 is about.

A signed tree head is not an admission, and this document does not
unify them.

### 1.6 The event payload

At `cas/` under the event's `payload` address: the canonical encoding
(§2.1) of a JSON object. A payload that is missing, does not hash to its
address, or does not decode as JSON is **absent** for every check but
§4.4, which reports it.

Members this document reads:

| key | |
|---|---|
| `outcome` | `"admitted"` or anything else; only `"admitted"` is *granted* |
| `actor.id`, `actor.algorithm`, `actor.publicKey` | the acting key id and key material, bound to signer 1 (§4.6.1) |
| `target` | `{group, version, kind, name?}` — the effective target after naming |
| `submittedTarget` | the signed target, verbatim |
| `spec` | the admitted spec |
| `identity` | present ⇔ the act was signed under `06` §1; its **presence**, not its value, is what `U` counts |
| `signed` | the complete request envelope, verbatim |
| `origin`, `derivedFrom`, `authority`, `nonce`, `expires` | the projection invariant (§4.6.1) |
| `resolvedAuthority` | the producer's account of the authority walk (§4.6.2) |
| `depth` | the recorded issuance depth on an Endorsement/Badge |
| `resolvedRefs` | the resolution manifest (§4.9) |
| `derivedObjects` | the kernel-derived objects this admission wrote (§4.10) |
| `policy` | the recorded decision (§4.7) |

---

## 2. Primitives

Everything in this section is restated in full so that no byte of a
report requires another document.

### 2.1 Canonical JSON

The encoding every hash on an r5e chain is computed over
(`06` §8, normative; the prose wins over any implementation).

**Encoding a decoded value:**

* **object** — `{`, then members joined by `,`, then `}`. Each member is
  the encoded key string, `:`, the encoded value. Keys are sorted by
  **UTF-8 byte order**. No space anywhere.
* **array** — `[`, elements joined by `,`, `]`.
* **string** — `"`, then the characters, `"`. Exactly two literal
  escapes: `"` → `\"` and `\` → `\\`. Every character U+0000–U+001F is
  the six-character `\u00xx` form with **lowercase** hex. Nothing else is
  escaped: the short forms `\n`, `\t`, `\r`, `\b`, `\f` are **not**
  emitted; `/` is never escaped; U+007F and everything above is raw
  UTF-8.
* **integer** — decimal, optional leading `-`, no leading zeros. `-0` is
  not canonical.
* `true`, `false`, `null` — those five, six and four bytes.
* **floats and exponents have no canonical encoding.** A value carrying
  one cannot be addressed; see §2.2.

**Parsing raw JSON under this rule** — the door that sees what a decoder
would already have thrown away — additionally refuses: a duplicate object
key; a trailing comma; `-0`; a leading zero; a fraction or an exponent; a
raw control character inside a string; an unpaired surrogate escape; a
`\u` escape that is not four hex digits; invalid UTF-8; trailing content
after the value. `\/` is legal input and decodes to `/`, which the
encoder then writes unescaped.

A verifier needs the parsing half only for the signed request inside a
payload's envelope (§4.6.1). Everything else it decodes may go through an
ordinary JSON reader.

### 2.2 Addresses

```
sha256:<64 lowercase hex>            an event payload or an admitted spec
bytes:sha256:<64 lowercase hex>      raw bytes admitted as a CasObject
event:sha256:<64 lowercase hex>      an event hash — a position on the log
```

Three predicates, and using the wrong one is a bug rather than a
nuance:

* `valid_address?` — any of the three forms;
* `object_address?` — `sha256:` or `bytes:sha256:` (fetchable from `cas/`);
* `event_address?` — `event:sha256:`.

`object_hash(a)` strips a leading `bytes:` or `event:` and returns the
rest unchanged for anything else; it is the key everything indexes on, so
that a `bytes:` citation and the file behind it are one lookup.

**The address of a decoded value** is `sha256:` + lowercase hex of
sha256 over its canonical encoding. When §2.1 has no encoding for the
value — that is, when it contains a float — the value **has no address**,
and every check that wanted one treats it as absent and reports the
mismatch it then finds. It is never an error that stops the run (§10).

### 2.3 Key ids and the algorithm registry

Registry v1 holds one algorithm: `ed25519`, tag `"ed25519"`, public key
32 bytes, signature 64 bytes.

```
key:<alg>:sha256:<64 lowercase hex>
    hex = sha256( uvarint(len(tag)) || tag || publicKeyBytes )
```

`uvarint` is unsigned LEB128. The tag is inside the hash, so the same 32
bytes under a future algorithm are a different key id and two registry
entries can never collide.

The **checkpoint fingerprint** is the older, unprefixed convention:
`sha256:<hex of sha256(publicKeyBytes)>`, with no tag and no `key:`
prefix. §1.5 says where each is used.

### 2.4 DSSE and the ed25519 profile

**PAE** — the bytes a signature covers:

```
"DSSEv1" SP LEN(payloadType) SP payloadType SP LEN(payload) SP payload
```

`LEN` is the decimal byte length; `SP` is one 0x20 byte; `payload` is the
**raw** payload bytes, not their base64.

**Verification** is RFC 8032 ed25519 behind explicit pre-checks. All four
must pass before the signature is even attempted; failing any of them is
indistinguishable from a bad signature, because neither is a valid
signature:

1. public key is exactly 32 bytes; signature is exactly 64;
2. the public key is a **canonical encoding**: read the low 255 bits as a
   little-endian integer `y` (mask the sign bit off byte 31); require
   `y < p`, `p = 2^255 − 19`;
3. the public key is **not small-order**: mask byte 31's sign bit off and
   compare the 32 bytes against libsodium's blacklist
   (`crypto_sign/ed25519/ref10/open.c`, `has_small_order`). Seven rows
   plus that masking cover the eight small-order points and the two
   non-canonical encodings `p` and `p+1`:

   ```
   0000000000000000000000000000000000000000000000000000000000000000
   0100000000000000000000000000000000000000000000000000000000000000
   26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc05
   c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac037a
   ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f
   edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f
   eeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f
   ```

4. the signature's scalar half — bytes 32..63, little-endian — is
   `S < L`, `L = 2^252 + 27742317777372353535851937790883648493`.

**base64** in the identity sense (`06` §0) is the standard alphabet,
padded, canonical: length ≡ 0 mod 4 and zero trailing bits. Where this
document says "base64" without qualification, an ordinary padded decode
is enough, except for the request envelope and actor key material in
§4.6.1, which must satisfy this canonical identity profile.

### 2.5 Instants

RFC 3339 with a **mandatory** offset, seconds required, at most nine
fractional digits, no `:60`. Formally:

```
YYYY "-" MM "-" DD ("T"|"t") hh ":" mm ":" ss [ "." 1*9DIGIT ]
    ( "Z" | "z" | ("+"|"-") hh ":" mm )
```

with a valid calendar date and time, offset hours ≤ 23 and minutes ≤ 59.
Anything else is not an instant. Comparison normalises to UTC and
compares at the **full declared precision**, to nine digits: two instants
a nanosecond apart are two instants, and a term boundary that swallowed
the difference would put a moment of authority in or out of a term by
accident of truncation.

A comparison in which either side is not an instant **fails**: it is
neither less, equal, nor greater. Every rule below that compares
instants says what failing means there, and the answer is always the
conservative one — a term nobody can compare contains nothing and
narrows nothing.

### 2.6 Reading and spelling a bundle's values

A bundle is a file somebody handed the reader. Four rules make every
check total.

**Reading.** A path like `payload.actor.id` answers `null` the moment the
walk is standing on something that is not an object. It is never an
error: "nothing recorded there" is the honest answer and the checks
below are written against it. The same applies one level up: a key this
document reads as an object and finds holding something else is read as
the **empty object**, and a key read as a list and holding something
else is read as the **empty list**. So a payload whose `authority` is
the string `"x"` cites no authority, rather than stopping the run.

**Spelling** — written `q(v)` throughout this document. Findings quote
values back at the reader, and how a value is spelled is one rule:

| value | `q(v)` |
|---|---|
| `null` | `nil` |
| `true` / `false` | `true` / `false` |
| integer | decimal, optional leading `-` |
| float | `<non-canonical number 0x…>`, the sixteen lowercase hex digits of the value's IEEE-754 binary64 **big-endian bit pattern**. §2.1 admits no floats, so the value is outside the protocol's number space and there is no canonical decimal for it; the bit pattern is lossless and is the same sixteen characters in every language. Shortest-round-trip decimal is not: the digits agree everywhere and the exponent formatting does not, which is the kind of disagreement this document exists to prevent |
| string | `"`, the escaped characters, `"` — see below |
| array | `[`, elements `q`-spelled and joined by `, `, `]`; `[]` when empty |
| object | `%{`, members as `q(key) => q(value)` joined by `, `, `}`, **keys sorted by UTF-8 byte order**; `%{}` when empty |

String escapes, and no others: `\` → `\\`, `"` → `\"`, and the nine named
control escapes `\0` (U+0000), `\a` (U+0007), `\b` (U+0008), `\t`
(U+0009), `\n` (U+000A), `\v` (U+000B), `\f` (U+000C), `\r` (U+000D),
`\e` (U+001B). Every other character below U+0020, and U+007F, is
`\x{<lowercase hex, no leading zeros>}`. Everything else is raw UTF-8.

`q` is not the canonical encoding and is never hashed. It exists so that
a sentence containing a value is the same sentence in every
implementation.

**Interpolating**, written `text(v)`. Half the report's sentences read
better with the value bare — `expired bytes:sha256:…`, `at seq 12` — and
they still have to answer for a bundle that put a map where the chain
wants an address. So:

| value | `text(v)` |
|---|---|
| a string | itself, unquoted and unescaped |
| `null` | **nothing at all** — an empty span |
| an integer | decimal, optional leading `-` |
| anything else | `q(v)` |

`null` renders as nothing on purpose: the sentence around it already says
what is missing, and `for event seq nil` reads worse than `for event seq `.
Wherever a rule below says a value is *interpolated as text*, this is the
function it means; wherever it writes `q(v)`, it means the table above.

**Comparing `seq`.** Every comparison, ordering or selection on a `seq`
in this document — `seq < s` and "earliest" in §4.6.2, "lower" in §§4.9
and 4.10, "smallest" in §4.6.2, "greatest" in §7.3 — is defined between
**integers only**. Where either side is not an integer the comparison
is **false**: a `seq` somebody wrote as `"2"` never establishes
"earlier", never satisfies `seq < s`, and is never selected as greatest
or earliest. Where seqs are put in display order, the ones that are not
integers sort after every integer, among themselves in chain order.
§4.1 has already reported such a `seq` as not contiguous; this rule is
what every later check does with it, and it is the conservative answer
— the one every implementation can give without deciding how a string
orders against a number.

**Set members.** Where this document collects values into a set that is
deduplicated, sorted or printed — the actors of §4.5, the key sets of
§4.6.3, the contested predecessors of §4.6.2, the roots of §7.3, the
claims of §8 — a member's **key** is the string itself when the value
is a string and `q(v)` otherwise. A set deduplicates by that key, sorts
by it in UTF-8 byte order, and prints it. A payload whose `actor.id` is
`{}` is therefore one actor, spelled `%{}`, wherever actors are counted.

### 2.7 The Merkle tree (RFC 9162)

Restated here in full. This document says a reader needs no other, and a
pointer at another RFC's section numbers is not that.

**Hashing.**

```
hash_leaf(d)        = SHA-256(0x00 || d)
hash_interior(l, r) = SHA-256(0x01 || l || r)
```

The leaves are the event `hash` **strings**, hashed as their UTF-8 bytes
— not the 32 raw bytes the hex denotes. That is a choice, and it is the
choice the chain was built under.

**The tree hash.** With `k` the largest power of two **strictly less
than** `n`:

```
MTH({})     = SHA-256()            // of zero bytes
MTH({d0})   = hash_leaf(d0)
MTH(D[n>1]) = hash_interior(MTH(D[0:k]), MTH(D[k:n]))
```

**The audit path** for the 0-based leaf index `m`, deepest-to-root — the
first element is the sibling nearest the leaf:

```
PATH(0, {d0})   = {}
PATH(m, D[n>1]) = PATH(m, D[0:k]) : MTH(D[k:n])        when m < k
                = PATH(m-k, D[k:n]) : MTH(D[0:k])      when m >= k
```

**Inclusion verification**, iteratively, for leaf `d` at index `m` in a
tree of `n` leaves against `root`:

```
fn := m; sn := n - 1; r := hash_leaf(d); p := the path, in order
loop:
  if fn = 0 and sn = 0:  succeed iff p is empty and r = root
  if sn = 0:             fail            // p is not empty here
  if p is empty:         fail
  c := the first element of p
  if fn = sn and fn is even:              // a stray last node at this level
      fn := fn >> 1; sn := sn >> 1        // c is NOT consumed
  else:
      if fn is odd: r := hash_interior(c, r)
      else:         r := hash_interior(r, c)
      fn := fn >> 1; sn := sn >> 1; drop c from p
      if fn = 0 and sn = 0: succeed iff p is empty and r = root
  repeat
```

**The consistency proof** between the tree over the first `m` leaves and
the tree over the first `n` (`0 < m <= n`), `PROOF(m, D[n]) =
SUBPROOF(m, D[n], true)`:

```
SUBPROOF(m, D[m], true)  = {}
SUBPROOF(m, D[m], false) = { MTH(D[m]) }
SUBPROOF(m, D[n>m], b)   = SUBPROOF(m, D[0:k], b) : MTH(D[k:n])        when m <= k
                         = SUBPROOF(m-k, D[k:n], false) : MTH(D[0:k])  when m > k
```

**Consistency verification** of `proof` against `root_m` and `root_n`:

```
if m = n:  succeed iff proof is empty and root_m = root_n
otherwise (0 < m < n):
  if m is a power of two: prepend root_m to proof
  if proof is empty: fail
  seed := the first element; rest := the remainder
  fn := m - 1; sn := n - 1
  while fn is odd: fn := fn >> 1; sn := sn >> 1
  fr := seed; sr := seed
  for each c in rest, in order:
      if sn = 0: fail
      if fn is odd or fn = sn:
          fr := hash_interior(c, fr); sr := hash_interior(c, sr)
          if fn is even:
              repeat { fn := fn >> 1; sn := sn >> 1 } until fn is odd or fn = 0
      else:
          sr := hash_interior(sr, c)
      fn := fn >> 1; sn := sn >> 1
  succeed iff sn = 0 and fr = root_m and sr = root_n
```

If any leaf is absent — an event with no `hash` — **no tree is built**:
§4.2 and §4.3 report that instead of computing over a hole.

**Two equivalences, both normative.** In this verifier the proofs are
generated from the same leaves they are then verified against, so both
reduce, and an implementation may compute either side:

* the inclusion proofs of §4.2 verify **iff** `MTH(leaves)` equals the
  signed root — which §4.2 has already established before it generates
  them. The `inclusion proofs FAILED …` finding is therefore
  **unreachable**, and a verifier that computes the reduction and prints
  the all-verified line produces the same report as one that builds every
  path. The line is kept because it says what was established, and the
  finding is kept because the day the proofs come from somewhere else it
  becomes reachable;
* the consistency check of §4.3 succeeds **iff**
  `MTH(leaves[0:m])` equals the prior STH's `merkleRoot`.

## 3. The run, and the shape of a report

### 3.1 The run

1. Read `<bundle>/log.jsonl`. Absent → refuse (§9), exit 2.
2. Decode the log into events (§1.1).
3. Decode every event's payload that is present and parses (§1.6). This
   list — `decoded`, pairs of `{event, payload}` in chain order — is what
   every content check reads. **An event whose payload is missing or
   unreadable is absent from it**, and appears only in §4.1, §4.2 and
   §4.4.
4. If `--posture` was not supplied and the bundle carries an **admitted
   Badge instance**, refuse (§9), exit 2. If it was supplied with a value
   other than `house` or `commons`, refuse, exit 2.
5. Run the checks of §4 **in order**, each appending to `checked`,
   `findings` and `not checked`.
6. Sort the findings (§6).
7. Print (§3.2). Exit 1 if there is at least one finding, else 0.

### 3.2 The four blocks

Exactly this, with `\n` line endings:

```
r5e verifier -- bundle: <BUNDLE>
<blank>
checked:
<each checked line, prefixed with two spaces>
<blank>
epistemic scope of Kinds involved:
<the kinds block>
<blank>
findings:
<the findings block>
<blank>
not checked (state this wherever the output is quoted):
<each not-checked line, prefixed with two spaces>
```

followed by a final `\n`. The command-line tool prints this with one
further trailing `\n`, so **its standard output ends with `\n\n`**.

* `<BUNDLE>` is the bundle path **exactly as it was given on the command
  line** — not resolved, not made absolute, not normalised. A reader
  comparing two runs normalises it; the conformance kit does so by
  replacing the argument string with `<bundle>` (§11).
* The `checked` block is never empty in practice (§4.1 always appends).
  If it were, the line would be empty.
* The `findings` block is the findings each prefixed with two spaces, or,
  when there are none, the single line
  `  none -- every check above passed on this bundle's contents`.
* The kinds block already carries its own indentation (§8); when no
  KindDefinition is present it is the single line
  `  no KindDefinitions present in bundle`.

Nothing else is written to standard output. Diagnostics — the refusals of
§9 — go to standard error.

---

## 4. The checks, in execution order

The order is normative: it is the order the `checked` lines appear in.

| § | check | appends a `checked` line |
|---|---|---|
| 4.1 | chain | always |
| 4.2 | checkpoint / STH / Merkle | 1–3 lines, or findings |
| 4.3 | consistency with `--prior` | only with `--prior`, and only on success |
| 4.4 | payloads | always |
| 4.5 | claims | always |
| 4.6 | signatures, endorsements, identities | always, three lines |
| 4.7 | policy | only when some payload records one |
| 4.8 | kinds | never (it fills the epistemic-scope block) |
| 4.9 | refs | always |
| 4.10 | raw objects | only on a chain that carries some |

Throughout: `<n>` is a decimal integer with no padding and no thousands
separator; `q(v)` is §2.6; `<key>` and `<ref>` are strings printed
verbatim.

### 4.1 Chain integrity

**Input**: the events, in order.

**Algorithm.** Walk the events carrying `prev = sha256:` + sixty-four
`0` and `expected = 1`. For each event, in this order:

1. `seq ≠ expected` → problem `seq not contiguous (expected <expected>)`;
2. `prev` member ≠ the carried `prev` → problem
   `prev does not link to preceding event hash`;
3. the `hash` member ≠ the address of the event object with `hash`
   removed (§2.2) → problem
   `recorded hash <short> != recomputed <short> (event bytes were altered after recording)`.

Then carry `prev` = this event's `hash` member (whatever it is, including
absent) and `expected` = `seq + 1` when `seq` is an integer, else
`expected + 1`. A malformed line therefore costs exactly one position and
does not cascade.

`<short>` renders a hash for a human: `sha256:` + the first twelve hex
characters + `...` for a string starting `sha256:`; `(absent)` for
`null`; `q(v)` for anything else. An event with no canonical encoding
(§2.2) has no recomputed hash, so it prints `(absent)`.

**Checked line**, when there are no problems:

```
chain: intact -- <n> events, seq contiguous, every hash recomputed from canonical encoding, every prev link verified
```

`<n>` is the number of events.

**Checked line**, when there are:

```
chain: BROKEN -- <n> events read, <m> integrity failure(s)
```

and each problem is a finding:

```
tamper: event seq <q(seq)> -- <problem>
```

Note `q(seq)`: a malformed line has `seq` `null` and prints `nil`.

### 4.2 The checkpoint, the STH, and the Merkle root

**Input**: `manifest.checkpoint`, `manifest.signer.publicKey`, the events.

The **bundled public key** is `manifest.signer.publicKey` base64-decoded
to exactly 32 bytes. Anything else — the member absent, not a string, not
base64, not 32 bytes — is *no public key*.

Dispatch on the checkpoint's shape (§1.5):

*Unreadable manifest* → finding:

```
no readable manifest.json -- checkpoint not checkable
```

*No `checkpoint` member, or one that is neither shape* → finding:

```
no checkpoint in manifest -- nothing attests the chain head
```

*The legacy placeholder* (an object with `root`, without both `envelope`
and `checkpoint`) → finding:

```
unsigned checkpoint (legacy placeholder shape, seq <seq>) -- chain integrity rests on this bundle's own contents alone; nothing attests the head
```

where `<seq>` is the placeholder's `seq` member interpolated as text
(§2.6).

*The signed checkpoint.* Verify `envelope.signatures[0].sig` over
`PAE(envelope.payloadType, base64-decode(envelope.payload))` with the
bundled public key (§2.4).

* no bundled public key → finding
  `checkpoint is signed but the bundle carries no public key -- signature not checkable offline`
* the envelope is malformed (no `payloadType` string, no `payload`
  string, no `signatures` with a first element), or a base64 decode
  fails, or the signature does not verify → finding

  ```
  checkpoint signature FAILED verification against the bundled key (<reason>) -- the attested head cannot be trusted from this bundle
  ```

  The first signature is read under §2.6: a non-object has no `sig`,
  so it yields `invalid_signature_base64`, never a process error.

  `<reason>` is one of `malformed_envelope`, `invalid_payload_base64`,
  `invalid_signature_base64`, `signature_mismatch`.
* otherwise the payload bytes are parsed as JSON — the **signed claim**;
  a parse failure is the `signature_mismatch` path above.

Then three things, in order:

**(a) The key id.** If `signatures[0].keyid` equals the checkpoint
fingerprint of the bundled key (§2.3) →

```
checkpoint signature: verified (ed25519 over DSSE PAE) against bundled key <short-key> -- proves log integrity as attested by that key, NOT the key holder's identity
```

`<short-key>` is `sha256:` + the first twelve hex characters + `...` for
a `sha256:`-prefixed string, and `q(v)` otherwise. Otherwise a finding:

```
checkpoint key id <q(keyid)> is not the fingerprint of the bundled public key -- signature verified against a key the bundle does not honestly identify
```

**(b) The manifest's copy.** If the signed claim and
`manifest.checkpoint.checkpoint` are not **structurally equal** → finding:

```
manifest checkpoint claim differs from the DSSE-signed claim -- the signed bytes are authoritative
```

**(c) The claim's contents.** Dispatch on the *signed* claim:

*It carries `treeSize` and `merkleRoot`* — the STH shape. Let
`last_hash` be the last event's `hash` member (`null` when there are no
events) and `leaves` the list of every event's `hash` member.

* `claim.chainHead == last_hash` →

  ```
  STH: signed chain head matches the last event hash (seq <treeSize>)
  ```

  else finding:

  ```
  signed STH chain head <q(chainHead)> does not match last event hash <q(last_hash)> -- the log and the attested head disagree
  ```

* then exactly one of, in this order:
  * some leaf is not a string → finding
    `the log carries an event with no hash, so no Merkle tree can be built over it -- inclusion is not checkable against the signed STH root`
  * `treeSize ≠ <number of events>` → finding
    `signed STH tree size <treeSize> != <n> events in the bundle log -- the log and the attested tree disagree`
  * `merkleRoot` is not 64 hex characters → finding
    `signed STH merkle root is not a well-formed 32-byte hex hash`
  * otherwise, rebuild `MTH(leaves)` (§2.7):
    * it differs from the signed root → finding
      `merkle root rebuilt from the <treeSize> event hashes does NOT match the signed STH root -- the attested tree is not the tree this log builds`
    * else generate and verify an inclusion proof for every leaf. All
      pass →

      ```
      merkle: root rebuilt from <treeSize> event hashes matches the signed STH root; inclusion proofs generated and verified for all <treeSize> events
      ```

      else finding
      `inclusion proofs FAILED for event seq(s) <i, j, k> against the signed STH root`, the failing **1-based leaf indices** ascending, joined by `, `. §2.7's first equivalence makes this finding **unreachable** in this design — the proofs are generated from the leaves they are checked against, and the rebuilt root has already been compared — so no case in the conformance kit produces it, and none can.

*It carries `root` instead* — the pre-Merkle shape:

* `root == last_hash` →
  `checkpoint: signed root matches the last event hash (seq <claim.seq>)`
  else finding
  `signed checkpoint root <root> does not match last event hash <q(last_hash)>`
  (note: `root` interpolated as text, `last_hash` spelled with `q`);
* and, always, the finding
  `checkpoint predates Merkle STHs (no treeSize/merkleRoot) -- inclusion and consistency are not checkable from this bundle`.

*Neither shape* → finding
`signed checkpoint claim has neither STH nor chain-head shape -- not checkable`.

### 4.3 Consistency with an earlier export (`--prior`)

**Without `--prior`**: no checked line, and one not-checked line (§7).

**With `--prior PATH`**: `PATH` is a bundle directory or a
`manifest.json` directly — if it is a directory, `manifest.json` inside
it. Only that manifest's signed STH is read: never the prior bundle's
`log.jsonl`, its `cas/`, or its `kinds/`. This check asks one question —
is the log in front of the reader an append-only extension of the tree
head the earlier export signed — and a signed tree head is the whole of
what an earlier export attests. A prior bundle whose log or CAS is
corrupt, absent, or hostile therefore changes nothing here, and this
check says nothing about it.

1. Unreadable or not JSON → finding
   `prior checkpoint: no readable manifest at <path>` where `<path>` is
   the manifest path that was tried.
2. The prior manifest must carry a signed checkpoint (both `envelope` and
   `checkpoint`) **and its own bundled public key**, and that envelope's
   first signature must verify against that key, and the payload must
   parse. Any failure → finding
   `prior checkpoint: prior STH signature did not verify (or prior manifest has no signed checkpoint)`.
   The prior bundle's *log* is never read: what a prior export attests is
   its signed claim, and that is all this check needs.
3. `<note>` is `, signature verified against its own bundled key <short-key>`
   when the prior `keyid` equals its own bundled key's fingerprint, and
   `, WARNING: prior key id does not match its bundled key` otherwise.
4. Let `n` be the number of events here — the count of segments that
   became events, whatever their `seq` (§2.6 compares no `seq` here) —
   and `m = prior.treeSize`. Unless `m`
   is an integer `> 0`, `prior.merkleRoot` is a string, and it decodes as
   64 hex characters → finding
   `prior checkpoint carries no verifiable STH (treeSize/merkleRoot) -- consistency not checkable against it`.
5. Then, in order:
   * some leaf here is not a string → finding
     `the log carries an event with no hash, so no Merkle tree can be built over it -- consistency with the prior checkpoint is not checkable`;
   * `m > n` → finding
     `prior STH tree size <m> exceeds this log's <n> events -- this bundle cannot extend that checkpoint`;
   * otherwise compute `PROOF(m, D[n])` over this bundle's leaves and
     verify it against the prior root and this log's root (§2.7):
     * verified → checked line

       ```
       consistency: prior STH (tree size <m><note>) is consistent with this log (tree size <n>) -- the log extends the earlier checkpoint append-only, nothing before seq <m> was rewritten
       ```

     * not verified → finding

       ```
       prior STH (tree size <m>) is NOT consistent with this log -- the log the prior checkpoint attested is not a prefix of this one (rewrite, truncation, or split view)
       ```

### 4.4 Payloads

**Input**: the events.

An event's payload is *present* iff its `payload` member is an object
address and the object is intact at it (§1.2). An event with no `payload`
member is treated as citing the empty string, which is not an address.

**Checked line** (always):

```
payloads: <present>/<total> event payloads present in bundle CAS and matching their address
```

**Findings**, one per absent payload, in event order:

```
gap: payload <address> for event seq <seq> is missing from the bundle (or does not hash to its address) -- that event's content cannot be examined
```

`<address>` is the `payload` member interpolated as text, or the literal
`(absent)` when the member is `null`. `<seq>` is interpolated as text.

### 4.5 Claims

**Input**: `decoded`.

* `granted` = payloads with `outcome == "admitted"`;
* `denied` = payloads with `outcome == "denied"`;
* `actors` = the distinct `actor.id` values over **all** decoded
  payloads, `null` dropped, in **order of first appearance** (which,
  because payloads are in chain order and each names one actor, is order
  of first act). Distinct, and printed, **by member key** (§2.6): an
  `actor.id` that is not a string is one actor, spelled `q(v)`.

**Checked line** (always):

```
claims: <granted> admissions, <denied> denials, by <n> actor(s) (<actors joined by ", ">) -- actor identity is a recorded fingerprint, NOT a verified signature
```

With no actors at all the parenthesis is empty: `by 0 actor(s) ()`.

### 4.6 Identity — three lines

`06` §9's three lines, computed over `decoded` and the reader's pins.
They are appended in the order below, and their findings are
accumulated in the order signatures, endorsements, identities, shapes.

Throughout this section, `granted` is the decoded payloads with
`outcome == "admitted"`, in chain order, and the **Kind path** of a
payload is `<target.group>/<target.version>/<target.kind>`, built by
interpolation (so a missing segment contributes nothing and the slashes
remain).

#### 4.6.1 `signatures:`

**Counts** (§5): `T` = the number of granted payloads. `U` = the number
of **all** decoded payloads with no `identity` member at all. `S` = the
number of granted payloads that pass the complete signature profile and
actor binding below (including `identity: signed`).

**Verifying one payload.** Let `envelope = payload.signed`. The checks
below establish a signature by the recorded actor, not merely a signature
under arbitrary bytes supplied by the producer. In this order, the first
failure is the whole payload's failure:

1. `payload.identity` is not the string `signed` → `the recorded identity is not signed`;
2. `envelope` is not an object → `carries identity but no signed envelope`;
3. it does not have exactly the keys `payloadType`, `payload`, `signatures`,
   `publicKeys` → `the recorded envelope does not have exactly payloadType, payload, signatures, publicKeys`;
4. `envelope.payloadType` is not exactly
   `application/vnd.r5e.admission-request+json;v=1` →
   `the recorded payloadType is not the admission request type`;
5. decode `envelope.payload` as **canonical base64** (the rule below,
   with `what = payload`);
6. `envelope.signatures` is not an array → `the recorded signatures are not a list`;
   its length is not 1 or 2 → `the recorded envelope must carry 1 or 2 signatures`;
7. build the key table using the rule below;
8. for each signature in order:
   * not an object → `a malformed signatures entry`;
   * does not have exactly `keyid` and `sig` →
     `the recorded signatures entry does not have exactly keyid, sig`;
   * decode `sig` as canonical base64 (`what = signature`);
   * no key table entry for `keyid` → `no recorded publicKeys entry for signer <keyid>`;
   * the §2.4 ed25519 verification over `PAE(envelope.payloadType,
     payload bytes)` under that entry's key fails →
     `the signature by <keyid> does not verify over the recorded payload`;
9. let `signer` be the **first** signature's key id and `key` its table
   entry. Read `payload.actor` as an object (§2.6), then in order:
   * `actor.id != signer` → `the recorded actor.id <q(actor.id)> is not signer 1 (<signer>)`;
   * `actor.algorithm != key.algorithm` → `the recorded actor.algorithm does not match signer 1`;
   * `actor.publicKey` is not canonical base64 decoding to `key.bytes` →
     `the recorded actor.publicKey does not match signer 1`.

**Canonical base64** (`what` is the field description above): not a string
→ `the recorded <what> is missing`; not decodable by standard padded base64
→ `the recorded <what> is not base64`; its standard padded re-encoding
is not byte-identical to the input → `the recorded <what> is not canonical base64`.
This applies the identity profile of §2.4, including zero trailing bits.

**Key table.** `envelope.publicKeys` must be a non-empty array, otherwise
`the recorded publicKeys must be a non-empty list`. Process entries in
order, stopping at the first failure:

* not an object → `a malformed publicKeys entry`;
* does not have exactly `keyid`, `algorithm`, `bytes` →
  `the recorded publicKeys entry does not have exactly keyid, algorithm, bytes`;
* decode `bytes` as canonical base64 (`what = public key`);
* `algorithm` is not a §2.3 registry entry → `the recorded public key algorithm is not registered`;
* byte length differs from that entry's public key length →
  `the recorded public key length does not match its algorithm`;
* derive `id = key_id(algorithm, bytes)` using §2.3; `keyid != id` →
  `the recorded publicKeys keyid <text(keyid)> does not match its key bytes (<id>)`;
* `id` already occurs in the table → `the recorded publicKeys carries <id> twice`.

Otherwise insert `id → {algorithm, bytes}`. No entries are ignored and no
duplicate overwrites an earlier key. The kernel uses these same key-id,
algorithm, cardinality and actor-is-first-signer requirements at admission.
The independent verifier checks them again because a producer can assemble
and sign a log the kernel would never have admitted. This does not replay
admission policy, nonce state, expiry, or the Kind's signature requirements.

Each failure is a finding `signature: seq <seq> -- <reason>`, one per
payload, in chain order.

**The projection invariant.** For every granted payload with an
`identity` member (whether or not its signatures verified), decode
`envelope.payload`'s bytes with the **canonical parser** (§2.1) — an
ordinary JSON reader would accept bytes the chain's own encoding rules do
not.

Two outcomes, and they are different findings, so which is which is part
of the rule. The parser's **input** refusals — a duplicate object key, a
trailing comma, `-0`, a leading zero, a fraction or an exponent, a raw
control character in a string, an unpaired surrogate, a malformed `\u`
escape, invalid UTF-8, trailing content — make the request undecodable,
and the single problem below is the whole result. Everything else the
parser accepts and the comparison judges: notably `\n`, `\t`, `\r`,
`\b`, `\f` and `\/` are legal *input* (only the **encoder** never
emits them), so a request carrying one decodes to a value that differs
from the record, and what catches it is the field comparison rather than
the parser. If the envelope
is not an object, the payload is not base64, the parse fails, or the
decoded request is not a JSON object, the single problem is:

```
the signed request cannot be decoded, so nothing about it can be projected
```

Otherwise, compare, **in this order**:

| field | signed side | recorded side |
|---|---|---|
| `origin` | `request.origin` | `payload.origin` |
| `actor.id` | `request.actor` | `payload.actor.id` |
| `submittedTarget` | `request.target` | `payload.submittedTarget` |
| `derivedFrom` | `request.derivedFrom` | `payload.derivedFrom` |
| `authority` | `request.authority` | `payload.authority` |
| `nonce` | `request.nonce` | `payload.nonce` |
| `expires` | `request.expires` | `payload.expires` |

Each structural inequality is one problem:

```
the signed request's <field> is <q(signed)> and the record says <q(recorded)>
```

Then, when `payload.spec` is an object or an array, its address (§2.2) is
compared with `request.specAddress`; a difference is one more problem,
after the seven:

```
the signed request covers specAddress <q(request.specAddress)> and the recorded spec hashes to <q(address)>
```

(A `payload.spec` that is neither object nor array yields no address and
this comparison is not made.)

Then the **target projection**, appended after the above. Let
`submitted = payload.submittedTarget` and `effective = payload.target`,
each read as an object (§2.6, so a non-object is empty). For `group`,
`version`, `kind` in that order, an inequality is:

```
the signed target's <field> is <q(submitted[field])> and the effective target's is <q(effective[field])>
```

and then, only when `submitted.name` is a **string** and differs from
`effective.name`:

```
the signed target names <q(submitted.name)> and the admission was recorded under <q(effective.name)>
```

A name the *kernel* assigned — `content` and `server` naming — is not
re-derivable from the payload and is deliberately not guessed at; §7
says so on every run.

Every problem is a finding `projection: seq <seq> -- <problem>`, all of
one payload's before the next payload's, in chain order, and all
projection findings after all signature findings.

**Checked line**:

```
signatures: <S> of <T> admissions signed and verified with the keys on their payloads; <U> legacy unsigned
```

#### 4.6.1a Recorded denials

A post-identity kernel records a denial only after envelope form and all
signatures have verified (`06` §2). Malformed credentials and invalid
signatures are unrecorded refusals. A recorded denial therefore receives
the same signature-profile and recorded-actor binding checks as a grant.

Let `D` be all decoded payloads with `outcome == "denied"`, and `Q` those
members of `D` carrying an `identity` member. For each member of `Q` in
chain order, apply §4.6.1's signature check. Failures use its `signature`
code and text. Independently decode the signed request using its projection
parser; an undecodable or non-object request produces the same single
`projection` problem. For a readable request, compare only these copied
fields, in order: `origin`, `submittedTarget`, `derivedFrom`, `authority`,
`nonce`, `expires`. Mismatches use §4.6.1's projection text and code.

The recorded actor remains **signer 1**, even when the signed request
claims another actor and is rejected for that reason. The submitted spec
and effective target travel beside the signed request; their mismatch can
also be the reason for rejection. These three comparisons are therefore
**disclosures**, not producer projection failures, on a denied payload.
They never depend on trusting the producer's `reason` string.

For each readable request in `Q`, calculate §4.6.1's full projection
problems and remove its copied-field problems, preserving order. When the
recorded spec is neither an object nor array, append:

```
the recorded spec is absent or not an object or array; signed specAddress <q(request.specAddress)> cannot be checked
```

For each remaining problem append a not-checked line, in chain order:

```
denied input at seq <text(seq)> is not bound to the signer: <problem>; this can be the input the node rejected, not a forged record
```

When `D` is nonempty, print this checked line immediately after `signatures:`:

```
denial signatures: <verified> of <length(Q)> recorded denials signed and verified with the keys on their payloads; <projected> of <length(Q)> copied request projections match
```

`verified` counts members of `Q` passing the whole signature profile;
`projected` counts those with no copied-field projection problems. The
two counts are independent. Grant counts `T` and `S` do not change; `U`
already counts missing identity fields across all outcomes.

Let `denied_unsigned = length(D) - length(Q)`: this counts only absence of
the `identity` member, including when an envelope is still present. An
explicit null or other invalid identity value remains in `Q` and fails
the signature check. When `denied_unsigned > 0`, append
`; <denied_unsigned> legacy unsigned denials` to the checked line. These
unsigned denials remain readable and produce no signature or projection
finding solely because the member is absent. The count is a disclosure
of missing evidence, not proof of the producer's historical version.

Also print, before the per-input disclosures above:

```
denial outcomes and reasons are the node's reports of rejection; signatures identify the request signer, not whether the rejection was correct or enforced
```

Immediately after that line, when `denied_unsigned > 0`, print:

```
<denied_unsigned> recorded denials have no identity member (legacy unsigned); their request signatures and copied-field projections were not checked; absence does not establish whether these records predate signatures or omitted them
```

These denial disclosures follow the other conditional identity not-checked
lines and precede the always-present lines. No denial-specific checked or
not-checked lines are printed when `D` is empty. Findings generation order
is grant signature problems, grant projection problems, denial signature
problems, then denial copied-field projection problems, before §4.6.2.
The final §6 sort is unchanged.

#### 4.6.2 `endorsements:`

This is where the producer's account of a derivation stops being enough.

**The index.** Fold the decoded payloads in chain order; a payload with
`outcome ≠ "admitted"` contributes nothing — a denial endorsed nobody,
revoked nothing and succeeded no one. Let `ref(event)` be `event:` followed by
the event's `hash` when it is a string, by nothing when it is `null`, and
by `q(hash)` otherwise. By the payload's Kind path:

* `core.r5e.io/v1/Endorsement` or `core.r5e.io/v1/Badge` → an entry in
  `events` under `ref(event)`, holding exactly the thirteen fields of a
  `resolvedAuthority` link:

  ```
  { "value":     ref(event),
    "kind":      <the Kind path>,
    "seq":       event.seq,
    "actor":     payload.actor.id,
    "subject":   spec.subject,
    "role":      spec.role,
    "scope":     spec.scope,
    "kinds":     normal_form(spec.kinds),
    "mayIssue":  spec.mayIssue == true,
    "notBefore": spec.notBefore,
    "notAfter":  spec.notAfter,
    "parent":    spec.parent."$ref",
    "depth":     payload.depth }
  ```

  A later entry at the same ref replaces an earlier one (two events
  cannot share a hash, so this cannot happen on a chain).
* `core.r5e.io/v1/Succession` → append an edge
  `{ref: ref(event), seq: event.seq, predecessor: spec.predecessor,
  successor: spec.successor, revoked_at: null}`.
* `core.r5e.io/v1/Revocation` → **first** stamp `revoked_at = event.seq`
  on the *first* edge whose `ref` equals `spec.revokes."$ref"` and whose
  `revoked_at` is still `null` (a later duplicate withdraws nothing that
  is already withdrawn and must not move the position the edge died at);
  **then**, when `spec.revokes."$ref"` is a string, append
  `{seq: event.seq, actor: payload.actor.id, ref: ref(event)}` to the
  revocation list under that string.

`normal_form(kinds)`: keep the strings, deduplicate, sort by UTF-8 byte
order; if `*` is present the result is exactly `["*"]`. Anything that is
not an array is `[]`. `covered?(narrow, wide)`: `normal_form(wide) ==
["*"]`, or every member of `normal_form(narrow)` is in
`normal_form(wide)`.

**The succession relation.** `edges_at(s)` = the edges with `seq < s`
whose `revoked_at` is `null` or `≥ s` — an edge is still live at the
revocation's own seq, which is what makes a successor's revocation of its
own edge valid. Both are §2.6 comparisons between integers: an edge whose
`seq` is not an integer is never live, and one whose `revoked_at` is not
is dead at every `s`. Walking from a key follows the **unique** live
edge in the chosen direction, stopping when there is none, when a key
repeats, **or when there is more than one**: if two or more live edges
leave (or enter) the key in the walking direction, the walk stops at
that key without extending the relation. A kernel never admits two, so
two is a relation somebody assembled, and ancestry is never established
through an ambiguous one. No finding is printed for the ambiguity
itself; the authority that then fails to resolve, or the subject that is
then not an ancestor, is reported by the paths below.

* `ancestors(k, s)` = `pred*(k, s)`, walking predecessors;
* `head(k, s)` = the last successor reached, or `k`;
* `matches(a, b, s)` = `a == b` and `a ≠ null`, or `a ∈ ancestors(b, s)`;
  `null` on either side without equality is `false`.

**`effective(E, s, ts)`** — `06` §5's recurrence, clause for clause, with
the numbering as the reason precedence. `s` and `ts` are the **citing
event's** seq and `ts`, never "now": an offline check whose answer moves
between Monday and Tuesday is not a check. Memoised on `E` within one
walk.

```
1. E already on the current path            -> (false, "cycle")
2. e = events[E]; e is absent or e.seq >= s -> (false, "not an authority event")
3. R = the earliest revocation of E with R.seq < s and matches(e.actor, R.actor, R.seq)
   R exists                                 -> (false, "revoked at " <> R.seq)
4. not (e.notBefore <= ts <= e.notAfter)    -> (false, "out of term")
5. e.parent is null                         -> (true, "root " <> e.actor, root = e.actor)
6. p = events[e.parent]
7. p exists and
     not matches(p.subject, e.actor, e.seq) -> (false, "parent subject")
     not p.mayIssue                         -> (false, "parent may not issue")
     not covered?(e.kinds, p.kinds)         -> (false, "kinds exceed parent")
     not term_within(e, p)                  -> (false, "term exceeds parent")
8. recurse on e.parent
     parent not ok                          -> (false, "parent: " <> parent reason)
9.                                          -> (true, "chain to root " <> root, root)
```

* clause 3's `R.seq` renders as a bare integer;
* clauses 2 and 3 compare `seq` under §2.6: an authority event whose
  `seq` is not an integer never satisfies `e.seq < s` and so is not an
  authority event for any act, and a Revocation whose `seq` is not one
  is never the earliest;
* clause 4 uses §2.5 comparison: an unparseable `notBefore`, `ts` or
  `notAfter` makes the term **not** contain `ts`;
* clause 7 is skipped entirely when `p` is absent — the recursion then
  reports `not an authority event` through clause 8;
* `term_within(e, p)` is `e.notBefore ≥ p.notBefore` **and**
  `e.notAfter ≤ p.notAfter`, with an unparseable instant on either side
  making it false — a term nobody can compare narrows nothing.

Clause 7 re-checks facts issuance already enforced. On a chain a kernel
wrote it can never fail; on a bundle somebody assembled it can, which is
exactly why it is here and why no separate forged-event rule is needed.

**`links(E)`** — the recorded chain, re-derived: `events[E]`, then
`events[parent]`, and so on to the root, stopping at an absent entry or a
repeat. The result is a list of the thirteen-field objects above, cited
event first.

**Citing admissions.** For each granted payload, let `refs =
payload.authority` and `entries = payload.resolvedAuthority`, each read
as a list (§2.6: anything that is not an array is the empty list). The payload is *citing* iff either is non-empty. `A` is the
number of citing payloads. For each citing payload and each `ref` at
index `i` of `refs` — this is one **result**, and `C` is the number of
results — with `s = event.seq`, `ts = event.ts`, `actor =
payload.actor.id`, `kind_path` the payload's Kind path, `record =
index.events[ref]`, `walk = effective(ref, s, ts)`, and `entry` the
element of `entries` whose `index` member equals `i` (or an empty object):

| # | condition | finding |
|---|---|---|
| 1 | `record` exists and not `matches(record.subject, actor, s)` | `authority-subject: seq <s> -- cites <ref>, which endorses <q(record.subject)> and not the acting key <q(actor)> or a key it succeeded` |
| 2 | the walk failed | `authority-ineffective: seq <s> -- cites <ref>: <reason>` |
| 3 | `record` exists and not `covered?([kind_path], record.kinds)` | `kind-outside-authority: seq <s> -- cites <ref>, which covers <q(record.kinds)>, for an act of <kind_path>` |
| 4 | `entry.chain` is absent | `projection: seq <s> -- cites <ref> and records no resolvedAuthority chain for it` |
| 4′ | `entry.chain` present and ≠ `links(ref)` | `projection: seq <s> -- records a resolvedAuthority chain for <ref> that this bundle does not derive (<a> link(s) recorded, <b> re-derived)` |
| 5 | for each revocation `r` of `ref` (in the order they were appended) with `record` present and not `matches(record.actor, r.actor, r.seq)` | `revocation-actor: seq <s> -- the Revocation at seq <r.seq> purports to withdraw <ref>, whose actor of record is <q(record.actor)>, and was made by <q(r.actor)>; it withdraws nothing and the chain stays effective` |

in that order within one result, and results in chain order, then by
`refs` index.

`R` counts the results whose walk succeeded **and** whose root is
admitted by a pin (§9.3). `X` counts the results whose walk failed.

**Contested successions**, appended after all of the above. Group the
edges by `predecessor`; a group is contested iff it holds an edge with a
`revoked_at` and another edge whose `seq` is **greater than that
`revoked_at`** — a successor named after one was withdrawn (§2.6: a
`seq` that is not an integer is greater than nothing). Sort the
contested groups by the predecessor's member key (§2.6); for each, with
`later` the first edge in the group (sorted by `seq` ascending, in
§2.6's display order) whose `revoked_at` is `null`:

```
contested-succession: <predecessor> has a revoked Succession and a later one (at seq <later.seq>); which continuation speaks for it is the reader's question, and the record is what they read
```

and, when there is no such `later` edge, the same line ending after
`and a later one`.

**Checked line**:

```
endorsements: <C> chains cited across <A> admissions; <R> resolved to a pinned root; <X> cut
```

with, when `X > 0`, ` (first at seq <s> by <ref>)` appended at the end of
the line — `s` and `ref` from the cut result with the **smallest seq**
in §2.6's display order (ties resolved by the first such result
encountered; a cut result whose seq is not an integer is first only
when no integer one exists).

#### 4.6.3 `identities:`

**Input**: `granted`, and the reader's `--posture`.

* `profiles` (`P`) — the distinct `actor.id` of granted payloads whose
  Kind path is `core.r5e.io/v1/Principal` and whose `spec.key` equals
  that same `actor.id`. A profile of somebody by somebody else is not a
  self profile and is not counted.
* *cites a badge* — a payload has an element of `resolvedAuthority` whose
  `chain`'s **first** link has `kind == "core.r5e.io/v1/Badge"`.
* `badge_users` (`B`) — the distinct `actor.id` of granted payloads that
  cite a badge.
* `badge_only` (`H`) — the keys in `B` that are not in `profiles` and
  that have at least one **signed** granted act (a payload with an
  `identity` member) and **all** of whose signed granted acts cite a
  badge. A key that has acted once as itself is not badge-only, however
  many badges it holds.
* **composition** — for each key in `H`, the set of `spec.subjectKind`
  values over every granted `core.r5e.io/v1/Badge` payload whose
  `spec.subject` is that key. When that set is exactly one of `person`,
  `agent`, `org`, `instrument`, `service`, the key is counted in that
  bucket; **in every other case** — badges that disagree, a value outside
  the five, a `null` one, or no Badge admission in this bundle at all —
  it is counted in `mixed`. Six buckets, every key in exactly one, so
  they sum to `H` and a reader can check the line against itself. It is
  computed **regardless of what the issuer declared**, because the issuer
  must not hold the switch for the check that watches issuers.
* every set above holds keys by **member key** (§2.6): an `actor.id`
  that is not a string is one key, spelled `q(v)`, in `P`, `B` and `H`
  alike, and a Badge's `spec.subject` is matched to it by the same key.
* **declaration** — the **first** granted payload whose Kind path is
  `core.r5e.io/v1/Deployment`, rendered
  `commons=<q(spec.commons)> by <actor.id> at seq <seq>`; `none` when
  there is none. It is printed and it decides nothing.

**Checked line**:

```
identities: <P> keys with self profiles; <B> keys acting under badges; <H> keys acting only under badges with no self profile; badge-only keys by declared kind: person <n>, agent <n>, org <n>, instrument <n>, service <n>, mixed <n>; deployment declaration: <declaration>; reader posture: <posture>
```

`<posture>` is `house`, `commons`, or `not stated` when the flag was not
given.

**Finding**, only when the posture is `commons` and `H > 0` — one line,
whatever `H` is:

```
badge-only-person: <H> key(s) act only under badges and publish no profile of their own — on a deployment that governs people's participation in the world, that is a principal who cannot speak for themselves (<the keys' member keys, sorted by UTF-8 byte order, joined by ", ">)
```

(Note the em dash and the `—` before "on a deployment": this line is
printed verbatim.)

#### 4.6.4 Stale shapes

Appended after the three lines' findings. For every granted payload whose
Kind path **ends with** `/PolicyShape` — any group, any version — read
the shape's five path-valued slots: `spec.action`, `spec.resourceType`,
`spec.resourceId`, and the `path` member of every object value of
`spec.context`.

`spec.context` is read as an **object whose values are objects**, and it
contributes one slot per value that is an object — that value's `path`.
A `context` that is an array, or one whose values are not objects,
contributes **no** slots, and the retired field sitting in one is
therefore not a finding: `05` §8 gives `context` object values, and this
check reports what the grammar names rather than what a substring search
would find. If any of them is exactly the string
`@actor.keyFingerprint`:

```
stale-shape: seq <seq> -- an admitted PolicyShape cites the retired envelope field actor.keyFingerprint (KS-7)
```

The check is over the slots and **not** over the whole spec: a
`description` explaining the removal is documentation, and a substring
search over the encoded spec read that as a use of it.

### 4.7 Policy

**Input**: `decoded`.

`recorded` = the `{seq, payload.policy}` pairs of every payload carrying
a `policy` member, in chain order. **If there are none, this check
appends nothing at all** — neither a line nor a finding.

Split `recorded` into `metas` (the `policy` value is an object) and
`malformed` (it is not).

Define, over `metas` in order:

* `engines` — the distinct engine names, sorted by UTF-8 byte order. A
  name is `meta.engine` when that is a string, `unstated` when it is
  absent or `null`, and `q(meta.engine)` otherwise.
* `cited` — the `{seq, meta.bundle}` pairs where `meta.bundle` is a
  string.
* `bootstrap` — the count of metas with `meta.bundle` absent or `null`
  **and** `meta.decision == "allow"`. An allow with no bundle in force is
  the bootstrap fixpoint: the Kinds and the first policy bundle must be
  admitted before any bundle can govern an admission.
* `denials` — the metas with `meta.decision == "deny"`.
* `errors` — the count with `meta.decision == "error"`.
* `broken` — the `cited` pairs whose object is not intact in `cas/`.
* `blind_denials` — the denials with `meta.bundle` absent or `null`,
  excluding the evidence-backed unevaluated wrappers defined in §4.7.1.
* `unexaminable` — the denials that are blind **or** whose seq is in
  `broken`.
* `absent_objects` — for each meta in order, and for `source`, `shape`,
  `engineBuild` **in that order**, when the value is a string and the
  object is not intact.
* `evaluations` — the count of metas whose `meta.evaluation` is a string.

**The evaluation record.** For every meta with a string `meta.evaluation`,
in order, fetch it from `cas/`:

* not fetchable → finding
  `gap: receipt at seq <seq> cites policy evaluation record <address>, which is missing from the bundle -- the input the engine was handed cannot be examined (spec/05 §8; an erased record reads as "input erased", not as a pass)`
* fetchable but not a JSON object → finding
  `gap: the policy evaluation record at <address>, cited by seq <seq>, is not a JSON object -- spec/05 §8 closes its schema`
* otherwise, in this order:
  1. the address is not in the manifest's `derivedObjects` (compared as
     bare `sha256:` hashes) → finding
     `gap: receipt at seq <seq> cites policy evaluation record <address>, which the export does not list under derivedObjects -- spec/05 §5: an evaluation record is a kernel-derived object and the export declares the class`
  2. for `engine`, `engineBuild`, `bundle`, `source`, `shape`,
     `decision`, `matched` **in that order**, where the record's value
     and the receipt's differ structurally → finding
     `policy: the evaluation record at <address> says <key> = <q(record value)> and the receipt at seq <seq> says <q(receipt value)> -- spec/05 §8 makes those equal, so one of the two is not the record of this decision`
  3. for `requestBytes` then `entitiesBytes`, where the value is not a
     string that base64-decodes → finding
     `policy: the evaluation record at <address>, cited by seq <seq>, carries <key> that is not base64 -- the bytes the engine was handed cannot be recovered, so the record cannot be replayed`
  4. `record.kindDefinition`: absent → nothing; a string that is not the
     spec address of any granted `core.r5e.io/v1/KindDefinition` payload
     on this chain → finding
     `policy: the evaluation record at <address>, cited by seq <seq>, names kindDefinition <value>, which is not the specAddress of any KindDefinition admitted on this chain (spec/05 §8)`;
     anything else → finding
     `policy: the evaluation record at <address>, cited by seq <seq>, carries kindDefinition <q(value)>, which is not an address`.

**Checked line** — one line, assembled from clauses:

```
policy: <|recorded|>/<|events|> receipts record a policy decision (engines: <engines joined by ", ">); <CITED>; <bootstrap> allowed with no bundle in force (bootstrap); <DENIALS><ERRORS><EVALUATIONS> -- the cited object is the policy the gate read, NOT proof that evaluating it yields the recorded decision
```

where `<|events|>` is the number of **events** (not decoded payloads) and

* `<CITED>` is `none cites an admitted policy object` when `cited` is
  empty; otherwise
  `<|cited|> cite an admitted policy object (<distinct> distinct), ` then
  `all <|cited|> present in bundle CAS and matching their address` when
  nothing is broken, else
  `<|cited| − |broken|> present in bundle CAS and matching their address, <|broken|> missing or altered (see findings)`.
  `<distinct>` counts distinct addresses.
* `<DENIALS>` is `denials: none`; or, when nothing is unexaminable,
  `denials: 1, citing the policy object that denied` for exactly one and
  `denials: <n>, each citing the policy object that denied` for more;
  or, when some are unexaminable,
  `denials: <n>, of which <m> cites no policy object this bundle can produce (see findings)` — `cites` for `m == 1`, `cite` otherwise.
* `<ERRORS>` is empty when `errors == 0`, else
  `; <errors> fail-closed on a malformed engine answer (a receipt, not a finding)`.
* `<EVALUATIONS>`, when `evaluations == 0`, is
  `; no receipt cites a policy evaluation record (spec/05 §8)` when
  `absent_objects` is empty, else
  `; <n> policy object(s) cited but absent (see findings)`;
  and when `evaluations > 0`, `; <evaluations> cite a policy evaluation record: ` followed by
  `each present, each declared kernel-derived, each agreeing with its receipt on engine, engineBuild, bundle, source, shape, decision and matched (spec/05 §8), with decodable requestBytes/entitiesBytes and a kindDefinition admitted on this chain`
  when there are neither evaluation findings nor absent objects, else
  `<n> of them could not be reconciled with the receipts that cite them (see findings)` where `<n>` counts both.

**Findings**, appended in this order: `absent_objects`, then the
evaluation findings, then

```
gap: receipt at seq <seq> cites policy object <address>, which is missing from the bundle (or does not hash to its address) -- the rule that decided cannot be examined
```

for each broken citation, then

```
gap: receipt at seq <seq> records a denial under engine <q(meta.engine)> with no policy object in force -- nothing in this bundle shows the rule that denied
```

for each blind denial, then

```
gap: receipt at seq <seq> carries a policy record that is not an object -- what decided is not readable
```

for each malformed one. And `absent_objects` reads:

```
gap: receipt at seq <seq> cites policy <key> <address>, which is missing from the bundle (or does not hash to its address)
```

#### 4.7.1 Composed upstream policy

A policy object may contain `upstreamPolicy`, the policy block for the
upstream decision within the same admission. Apply every §4.7 check to
that block independently, including bundle/source/build presence,
evaluation-record presence, the seven-field equality invariant, and
recorded request/entity bytes. An upstream record never borrows evidence
from the enclosing policy block.

After the top-level policy line, collect `{seq, meta.upstreamPolicy}` from
objects at that level carrying that member, in chain order. If the list
is nonempty, run §4.7 with that list as `recorded`, retaining the total log
event count as denominator and replacing the checked-line prefix `policy:`
with `upstream policy[1]:`. Use the same finding templates and append them
after that level's preceding findings. A non-object upstream value is a
malformed policy record; absence of the member contributes no record.
Repeat for upstream members at the next level with prefixes
`upstream policy[2]:`, and so on until no members remain. JSON has no
cycles, so this walk terminates. Each level has separate receipt and
evaluation counts; root receipt counts are never inflated by composition.

An **unevaluated refusal wrapper** has `evaluated: false`,
`reason: "upstreamRefused"`, `decision: "deny"`, explicit null `bundle` and
`evaluation`, empty `matched`, and an object `upstreamPolicy` whose decision
is also `"deny"`. Exclude this wrapper from `blind_denials` only when following
any similarly marked wrappers reaches an evaluated denial with intact bundle
and evaluation objects, no absent policy objects, and no evaluation-record
findings under §4.7. An absent, malformed, allowing, or errored upstream block
cannot supply denying evidence. All ordinary recursive checks still run.

When a level contains `n > 0` such evidence-backed wrappers, append this
clause immediately after its denial clause, before its error/evaluation clauses:

```
; <n> unevaluated refusal wrappers backed by consistent upstream denial evidence
```

Omit the clause when the count is zero. This reports consistency of the nested
evidence, not an additional execution or an independently established decision.

This checks the producer's recorded evidence for each layer. It does not
execute either policy engine or establish that an omitted layer was
unnecessary. The existing policy-decision not-checked line applies at
all levels.

### 4.8 Kinds

Reads `kinds/*.json` (§1.3) into the list §8 prints. It appends no
`checked` line and no finding: a Kind definition is evidence, not a
check.

It runs **before** §4.9, which reads the declarations out of it.

### 4.9 Refs — the resolution manifests

**Input**: `decoded`, the Kinds, `manifest.derivedObjects`.

Build an index. `by_hash` and `payload_addrs` are built over **all
events**, whether or not their payload decoded — a `hash` and a
`payload` address are on the log either way; the other members are
built over the decoded payloads:

* `by_hash` — every event by its `hash`;
* `payloads` — every decoded payload by its event's `hash`;
* `payload_addrs` — the set of every event's `payload` member;
* `spec_addrs` — the set of addresses (§2.2) of `payload.spec` for every
  granted payload whose `spec` is an object;
* `cas_objects` — for every granted payload of Kind path
  `core.r5e.io/v1/CasObject` whose `spec` is an object with a string
  `spec.address`, keyed by `object_hash(spec.address)`, holding
  `{seq, eventRef: "event:" <> hash, mediaType}`. **The first admission
  of an address wins**: a re-put is a second act, and what a citation
  names is the act the object's existence is owed to;
* `cas_expired` — the same, for Kind path `core.r5e.io/v1/CasExpired`;
* `derived` — the manifest's `derivedObjects`, as bare hashes;
* `kinds` — the read Kind definitions by `<group>/<version>/<kind>`.

**Entries.** For each decoded payload, `payload.resolvedRefs` when it is
an array, else nothing; each element paired with its event. Entries are
processed in chain order, then in array order.

**The declaration** an entry was produced under: the Kind definition at
the citing payload's Kind path; walk its `schema` by the entry's `path`
as an RFC 6901 pointer (`~1` → `/`, `~0` → `~`), where at each level a
segment descends into `items` when the level has an object `items` and
the segment is all digits, else into `properties[segment]` when that is
an object, else into `values` when the level has an object `values`, else
nowhere. The declaration is the `ref` member of the object reached. Any
step failing leaves the declaration **absent**, and the four declaration
checks below are simply not made — a Kind absent from the bundle is less
than `05` §10 asks for, and is why the export carries the Kinds at all.

For each entry:

* **not an object** → one finding, and nothing else about it:

  ```
  refs: event seq <seq> carries a manifest entry that is not an object: <q(entry)>
  ```

* otherwise dispatch on `entry.class`. Every finding below is prefixed:

  ```
  refs: event seq <seq>, pointer <q(entry.path)>, ref <q(entry.value)> <what>
  ```

  and `<what>` is what the tables give. A class that is not `kind`,
  `event` or `bytes` gives
  `records class <q(class)>, which is not a ref class`.

**`class: "kind"`** — with `hash = entry.admissionEvent` less any leading
`event:`, `target = by_hash[hash]`, `payload = payloads[hash]`, the
**first** matching row:

| condition | `<what>` |
|---|---|
| `entry.value` is not a string | `records no ref value` |
| `target` absent | `cites admission <q(entry.admissionEvent)>, which is not an event on this chain` |
| `target.seq` is not lower than the entry's own event seq (§2.6: a `target.seq` that is not an integer is never lower) | `cites an admission at seq <target.seq>, which is not lower than <seq>` |
| `target.seq ≠ entry.generation` | `records generation <q(entry.generation)>, but that admission is at seq <target.seq>` |
| `payload` absent | `cites an admission whose payload is missing from this bundle` |
| `payload.outcome ≠ "admitted"` | `cites an admission that was denied` |
| the instance path ≠ `entry.value` | `cites an admission of <q(instance path)>` |
| the spec address ≠ `entry.specAddress` | `records specAddress <q(entry.specAddress)>, but that admission's spec hashes to <q(address)>` |
| else | the declaration checks, with declared target `declaration.kind` and found `<the target payload's Kind path>` |

The **instance path** is the target payload's Kind path, `/`, and its
`target.name` — or, when there is no `target.name`, `event:` followed by
the admission event's hash. `server` naming deliberately records no
`target.name`, and the name is the admission event's own hash; the path
is rebuilt the way the kernel and replay build it.

**`class: "event"`** — with `hash = entry.value` less any leading
`event:`:

| condition | `<what>` |
|---|---|
| `target` absent | `names no event on this chain` |
| `target.seq ≠ entry.seq` | `records seq <q(entry.seq)>, but that event is at seq <target.seq>` |
| `target.seq` is not lower than the citing seq (§2.6) | `cites an event at seq <target.seq>, which is not lower than <seq>` |
| `payload` absent | `cites an event whose payload is missing from this bundle` |
| `payload.outcome ≠ entry.outcome` | `records outcome <q(entry.outcome)>, but that event is a <q(payload.outcome)> one` |
| the target's Kind path ≠ `entry.targetKind` | `records targetKind <q(entry.targetKind)>, but that event admitted <q(Kind path)>` |
| else | the declaration checks, with declared target `declaration.event` and found `entry.targetKind`; **then** the facet check |

The **facet check**: let `facet = declaration.outcome` or, when the
declaration is absent or carries none, `admitted`. Unless `facet ==
"any"` or the target payload is granted:

```
resolved to a denied event, but its property declares outcome <q(facet)>
```

**`class: "bytes"`** — with `address = entry.value` and `bare =
object_hash(address)`:

| condition | `<what>` |
|---|---|
| `address` is not an object address | `records a value that is not an object address` |
| the object is not intact | `names an object that is missing from this bundle (or does not hash to its address)` |
| `bare` is an event payload address | `names an event payload address — §4 partitions admitted raw bytes from what the kernel writes` |
| `bare` is an admitted spec address | `names an admitted spec address — §4 partitions admitted raw bytes from what the kernel writes` |
| else | the size, backing and declaration checks below, in that order |

* **size**: `entry.size ≠` the object's byte length →
  `records size <q(entry.size)>, but that object is <n> bytes`.
* **backing**: presence is not admission. When `cas_objects[bare]` exists,
  with `seq` and `eventRef` from it:
  * `seq` not lower than the citing event's seq (§2.6) →
    `names an object whose CasObject admission is at seq <seq>, not below this event's seq <citing>` + ` -- a citation cannot precede what it cites`;
  * else `entry.casObjectEvent ≠ eventRef` →
    `records casObjectEvent <q(entry.casObjectEvent)>, but the CasObject admission for that address on this chain is <eventRef> (seq <seq>)`.

  When it does not exist but `bare` is in `derived`: nothing when
  `entry.casObjectEvent` is absent **or `null`**, else
  `is listed in the export's derivedObjects, which have no CasObject admission, yet records casObjectEvent <q(entry.casObjectEvent)>`.

  When neither:
  `names an object that no CasObject admission on this chain put there, and that the export does not list under derivedObjects -- spec/05 §5: bytes present in a bundle is not bytes anybody admitted`.
* **declaration**: with declared class `bytes` and no declared target.

**The declaration checks**, made only when a declaration was found:

* the declaration's class — `kind` when the declaration object has a
  `kind` member, `event` when it has an `event` member, `bytes` when it
  has a `bytes` member, `unrecognized` otherwise — differs from the
  entry's class →
  `is recorded as a <class> ref, but its property declares a <declared class> ref`;
* else, when a declared target is given and it does not cover what was
  found — an **array** declaration covers by membership, a string by
  equality (an `event` refdecl accepts a list of Kinds: `parent` on an
  Endorsement may be either authority Kind) →
  `resolved to <q(found)>, but its property declares <q(declared)>`.

**Completeness**, appended after every entry's findings. Only granted
payloads whose `spec` is an object are asked. A **ref site** is a node in
the spec that is an object with exactly one member, `$ref`, whose value
is a string; its pointer is the RFC 6901 pointer to that node (`~` →
`~0`, `/` → `~1` in each segment), walking objects in key byte order and
arrays by index. Let `cited` be the ref-site pointers and `recorded` the
`path` member of every object entry. Then, as **multiset** differences:

```
refs: unresolved ref recorded without a manifest entry -- event seq <seq>, pointer <pointer>, ref <q(the ref string there)>
```

for each pointer in `cited − recorded`, then

```
refs: manifest entry at event seq <seq>, pointer <q(pointer)> names no ref in the admitted spec
```

for each in `recorded − cited`. A denial's spec may legitimately hold
refs nobody looked up — the denial may be the reason — so denials are not
asked.

**Checked line.** With no entries at all:

```
refs: no typed refs recorded on this chain
```

Otherwise, with `receipts` the number of distinct citing event seqs and
`counts` the entry counts by class — `entry.class` when it is a string,
`unstated` when it is absent or `null`, `q(entry.class)` for anything
else, and `malformed` for an entry that is not an object — sorted by
class name:

```
refs: <|entries|> typed refs recorded across <receipts>/<|decoded|> receipts (<class> <n>, <class> <n>); <VERDICT>
```

`<VERDICT>` is, when this check produced no findings:

```
every one re-derived from this bundle: kind refs resolve to an admission at a lower seq whose spec hashes to the recorded address, event refs to an event at the recorded seq with the recorded target Kind and outcome, bytes objects present, coinciding with no event payload address and no admitted spec address, and backed by the CasObject admission the entry names (or declared kernel-derived)
```

and otherwise `<n> could not be re-derived from this bundle (see findings)`.

### 4.10 Raw objects

The refs pass asks whether every citation is backed. This one asks the
other direction: whether every object the bundle carries is accounted
for. It uses the same index as §4.9.

* `declared` — walking the decoded payloads in order, for each
  `payload.derivedObjects` that is an array, every string element that is
  an object address, keyed by its bare hash, **first occurrence winning**,
  holding the address and the declaring event's seq;
* `objects`, `expired`, `derived` — the sizes of `cas_objects`,
  `cas_expired` and the manifest's `derived`.

**Findings**, in this order:

1. **unaccounted** — every file under `cas/` (§1.2), in **address
   order** (the shard names sorted, then the leaf names within each),
   whose bare hash is none of: an event payload address, an admitted spec
   address, a key of `cas_objects`, a member of `derived`:

   ```
   cas: the object at <bare> is in this bundle and nothing on the chain put it there -- no event payload, no admitted spec, no CasObject admission, and not listed under the export's derivedObjects (spec/05 §5)
   ```

2. **uncited derived** — the members of `derived`, sorted by UTF-8 byte
   order, that nothing on the chain cites. Four things count as citing
   one, and they are the four ways a derived object can be reached from
   the record: a receipt's `policy.evaluation`, a `bytes:`-prefixed
   `value` on a resolution-manifest entry, a `bytes:` string anywhere
   inside a **granted** payload's spec, and the `derivedObjects` of the
   payload whose own admission wrote it.

   ```
   cas: the object at <bare> is declared kernel-derived by this export and is cited by nothing on the chain -- no receipt's policy evaluation, no resolution manifest entry, no admitted spec and no payload's derivedObjects names it (spec/05 §5)
   ```

3. **the union** — `05` §5 makes the manifest's `derivedObjects` the
   **union over the payloads**, so both directions of disagreement are
   findings, each naming the address, and the export-only ones come
   first, each group sorted by bare hash:

   ```
   cas: the export lists <bare> under derivedObjects and no event payload declares it -- spec/05 §5 makes the manifest the union over the payloads, so this object is accounted for by the export alone and by nothing on the chain
   ```

   ```
   cas: the payload at seq <seq> declares <address> a kernel-derived object and the export does not list it under derivedObjects -- spec/05 §5 makes the manifest the union over the payloads; an export that lists fewer has lost the class, and every citation of this object reads as unbacked bytes
   ```

4. **absent declared** — every entry of `declared`, sorted by bare hash,
   whose object is not intact:

   ```
   gap: the payload at seq <seq> declares <address> a kernel-derived object, and it is missing from the bundle (or does not hash to its address) -- such an object has no CasObject admission to recover it from, so what the engine wrote cannot be examined
   ```

5. **public-record expiries** — for each granted payload of Kind path
   `core.r5e.io/v1/CasExpired` whose `spec` is an object with a string
   `spec.address`, find the **first** decoded payload holding a
   resolution-manifest entry that is an object with `class == "bytes"`,
   `retention == "public-record"`, a string `value`, and the same bare
   hash. When one exists:

   ```
   cas: event seq <seq> expired <address>, which the admission at seq <citing seq> cites at <pointer> with retention "public-record" -- a public-record object is never expired (spec/05 §5)<ORDER>
   ```

   `<ORDER>` is `; the citation was already on the chain when the expiry was admitted`
   when the citing seq is lower than the expiry's (§2.6: between
   integers, so a citing seq that is not one is never lower), and otherwise
   `; the citation is later than the expiry, so the object was re-admitted after being expired -- nothing was refused out of turn, and the chain still records that a now-public-record object was once removed`.
   The rule is about the chain as a whole; the order the two events
   landed in changes what a reader should conclude, so it is said rather
   than left to be worked out from two seq numbers.

**Checked line.** When `objects + expired + derived + |declared| == 0`
there is **no line at all**: a chain that never used a raw object has
nothing to say here, and `0 objects` on every such chain is noise.
Otherwise:

```
cas: <objects> object(s) admitted, <expired> expired, <derived> kernel-derived<DERIVED>; <VERDICT>
```

`<DERIVED>`, where `problems` is the uncited-derived findings followed by
the union findings:

* `derived == 0` and no problems → empty;
* `derived == 0` with problems →
  ` (<n> declared on the chain and not by this export -- see findings)`;
* `derived > 0` and no problems →
  ` (each cited by a receipt's policy evaluation, a resolution manifest, or an admitted spec, and the export's list is exactly the union of the payloads' own derivedObjects)`;
* `derived > 0` with problems →
  ` (<n> of them could not be reconciled with the chain -- see findings)`.

`<VERDICT>` is, with no unaccounted objects:

```
every object in this bundle's CAS is accounted for: an event payload, an admitted spec, an admitted CasObject, or a declared kernel-derived object
```

and otherwise
`<n> object(s) in this bundle's CAS are accounted for by nothing on the chain (see findings)`.

---

## 5. Counting

Ten counts, and the discipline behind them is one sentence: **a denial
resolved nothing and endorsed nobody.**

| | is | printed on |
|---|---|---|
| `T` | granted admissions | `signatures:` |
| `S` | granted admissions passing the complete signature profile and actor binding (§4.6.1) | `signatures:` |
| `U` | **all** decoded payloads with no `identity` member at all | `signatures:` |
| `C` | `(citing event, authority entry)` pairs — one per element of `authority` on a citing granted admission | `endorsements:` |
| `A` | granted admissions that cite an authority: non-empty `authority` **or** non-empty `resolvedAuthority` | `endorsements:` |
| `R` | results whose walk succeeded and whose root is admitted by a pin (§9.3) | `endorsements:` |
| `X` | results whose walk failed | `endorsements:` |
| `P` | distinct keys with a self profile | `identities:` |
| `B` | distinct keys that have cited a Badge | `identities:` |
| `H` | keys in `B` with no self profile whose every signed granted act cites a Badge | `identities:` |

`T`, `A` and `C` count **granted** admissions only: counting denials
would make a chain look busier the more it refused. `U` is the *absence*
of `identity` and nothing else — a defaulted `"unsigned"` would erase the
difference between a chain that predates signatures and one that stopped
using them, so the marker is absence and the definition is the only one.

On a denied event the verifier checks **signatures and projection and
nothing else**: no authority walk, no identity accounting, no refs
completeness.

Note that `A` counts a payload that records a `resolvedAuthority` while
citing no `authority` — that payload contributes to `A` and nothing to
`C`, which is the arithmetic a reader should expect to see on a bundle
whose producer wrote down a derivation it never claimed.

**Sort orders.** Every list a line or a finding prints is ordered, and
the order is part of the output:

| list | order |
|---|---|
| actors on `claims:` | first appearance on the chain |
| engines on `policy:` | UTF-8 byte order, deduplicated |
| ref classes on `refs:` | class name, UTF-8 byte order |
| badge-only keys in `badge-only-person` | UTF-8 byte order |
| the six composition buckets | fixed: `person, agent, org, instrument, service, mixed` |
| `root succeeded…` not-checked lines | root key id, UTF-8 byte order |
| contested successions | predecessor key id, UTF-8 byte order |
| Kinds in the epistemic-scope block | the sorted path of the file they were read from |
| findings | §6 |

## 6. Findings: codes, generation order, sort

### 6.1 The nine identity codes

`signature`, `projection`, `authority-subject`, `authority-ineffective`,
`revocation-actor`, `kind-outside-authority`, `stale-shape`,
`contested-succession`, `badge-only-person`. Each is a **parseable
prefix**: `<code>: ` and then prose. The first seven are followed by
`seq <n> -- `; `contested-succession` and `badge-only-person` are not,
because neither is about one event.

The older findings keep their prose prefixes — `tamper:`, `gap:`,
`cas:`, `refs:`, `policy:` — and are prefixes in exactly the same sense.
The prose is the verdict; **a code is an index into it, never a
substitute.**

### 6.2 Generation order

Findings are accumulated as the checks run, and this order survives ties
in the sort, so it is normative:

1. §4.1 chain, per event ascending, and within one event: seq, prev, hash;
2. §4.2 checkpoint, in the order the dispatch produces them;
3. §4.3 consistency;
4. §4.4 payloads, per event ascending;
5. §4.6.1 every `signature` finding (chain order), then every
   `projection` finding (chain order, and within one payload in the order
   §4.6.1 lists), then §4.6.1a denial signature findings and denial
   copied-field projection findings;
6. §4.6.2 per citing payload (chain order) and per `authority` index, the
   five in the order of the table; then the contested-succession lines;
7. §4.6.3 `badge-only-person`;
8. §4.6.4 `stale-shape`, chain order;
9. §4.7 policy: absent objects, evaluation findings, broken citations,
   blind denials, malformed records;
10. §4.9 refs: per entry (chain order, then array order), then the
    completeness findings per payload (missing, then extra);
11. §4.10 raw objects: unaccounted, uncited derived, union, absent
    declared, public-record expiries.

### 6.3 The sort

Findings are sorted by a key derived from **the rendered line**, because
a finding *is* a string: what a reader quotes is the sentence, so the
sentence is the record and the ordering is read back out of it.

Match the line against

```
^([a-z-]+): (?:.*?)seq (\d+)
```

— that is: a code of one or more lowercase letters and hyphens, then
`: `, then the shortest run of any characters (including none) up to the
first occurrence of `seq ` followed by one or more digits.

* on a match, the key is `(the digits as an integer, the code as a
  string)`;
* on no match, the key is `(-1, the whole line)`.

Sort ascending, comparing the first element and then the second. Integers
compare numerically; **strings compare by UTF-8 byte order**, which is
what orders both the codes of two findings at one seq and the full text
of two unmatched lines. A key with `-1` therefore sorts before every
matched one, and unmatched lines are ordered among themselves by their
whole text. **The sort is stable**: findings with equal keys stay in the
order §6.2 generated them.

## 7. The not-checked block

The block is what makes the rest worth anything, and it is printed on
every run, in this order:

1. **the checkpoint-key line** — one of two, and the difference is one
   word, because a pin is the only thing that can tie the key to
   anything and it comes from the reader rather than from the bundle.
   Let `node_key` be the §2.3 key id derived from `manifest.signer.publicKey`
   with algorithm `ed25519` — **not** `manifest.signer.keyId`, and not
   the checkpoint's `keyid`, both of which are the older fingerprint
   convention (§2.3). When the manifest, the key, or the derivation is
   unavailable, `node_key` is absent and never matches a pin.

   *When some pin's `key` equals `node_key`:*

   ```
   key-to-identity binding: the checkpoint key is pinned by this reader -- the binding is the reader's own, not the chain's (spec/03)
   ```

   *Otherwise:*

   ```
   key-to-identity binding: the checkpoint key is self-declared -- no endorsement chain ties it to a person, office, or deployment (spec/03)
   ```

   A pin matches here on its `key` alone: its `kinds` and its term decide
   what it admits (§9.3), not whether the reader has named this key.

2. **the two legacy identity lines**, printed only when `U > 0` — on a
   chain where every admission is signed they would be false, and a
   not-checked block that lists checks the run *did* perform is worth as
   little as one that omits checks it did not:

   ```
   admissions are not signed: this bundle carries payloads with no identity member (legacy unsigned), and nothing about those acts is proven by signature; absence does not establish whether these records predate signatures or omitted them
   actor fingerprints are asserted at admission, not proven by signature
   ```

   The first line carries the same absence clause as the denial
   disclosure (§4.6.1a) and for the same reason: `U` counts the absence
   of the `identity` member and nothing else (§5), so a producer who
   deleted the member and one who admitted before signatures existed are
   indistinguishable to this run. A line that named either of them would
   assert a provenance this verifier cannot check.

3. **the succeeded-root lines**, one for each root a cited chain resolved
   to that has itself been succeeded on this same bundle. Collect the
   roots: for every decoded **granted** payload and every element of its
   `authority`, the `root` of `effective(ref, event.seq, event.ts)` when
   the walk succeeded. Deduplicate and sort by member key (§2.6). For
   each, find the first live edge **in chain order** (`edges_at(tip)`,
   where `tip` is one more than the greatest **integer** `seq` on the
   chain — or 1 when there is none) whose `predecessor` is that root;
   when there is one — and when two are live, the first in chain order
   is the one printed, the walk of §4.6.2 having stopped at the fork:

   ```
   root succeeded at seq <edge.seq> by <edge.successor>; not trusted unless pinned
   ```

   A pin names a key, not a principal. Letting succession extend the
   reader's trust would let the bundle enlarge the set of keys the reader
   trusts, which is the one direction a reader can never audit — so the
   verifier does not follow it, and says so rather than leaving the
   reader to notice. A reader who accepts the succession pins the
   successor too.

4. **the conditional line**, printed when the bundle carries the thing it
   is about — a block that listed every gap in every checker
   on every run would be read by nobody, and the ones that matter would
   be the ones lost in it. When some granted payload's Kind path **ends
   with** `/PolicyShape`:

   ```
   a PolicyShape citing a retired envelope field is refused by the **policy engine** at authorize and not by the kernel (spec/06 §11): the envelope grammar belongs to the engine, and the kernel does not interpret a shape's paths. On a deployment running no engine, or one that does not implement the grammar, such a shape is admitted and the stale-shape finding is the only signal there is
   ```

   (Printed on one line, with the `**` characters literal.)

5. **the five always-lines**, verbatim, in this order:

   ```
   the policy decision itself: a recorded decision is never re-derived -- this verifier runs no policy engine; it establishes that the policy object a receipt cites is present and unaltered, not that evaluating it would yield the recorded outcome
   endorsement and badge terms are compared against timestamps this deployment wrote; sequence order is proven, wall-clock validity is not
   kernel-assigned instance names (content and server naming) are not re-derived from the signed target, which carries no name for them
   equivocation/split-view: consistency is proven only between the checkpoints presented to this run; detecting a forked log served to different audiences requires independent witnesses gossiping STHs
   completeness attestations (none present; absence of events from the world is never provable)
   ```

6. **the prior-export line**, printed only when `--prior` was **not**
   given (with it, §4.3 has something to say instead):

   ```
   consistency with an earlier checkpoint: no prior export presented (pass --prior PATH_TO_EARLIER_BUNDLE)
   ```

## 8. The epistemic scope of Kinds involved

One entry per file read in §4.8, in that order. When there are none, the
block is the single line `  no KindDefinitions present in bundle`.

Each entry is, with exactly this indentation:

```
  <group>/<version> <kind><FLAG>
    naming: <mode><DETAIL>
    description: <text>
    derivedFrom: <address>
    claims: <the claims, joined by "; ">
    does NOT claim: <the doesNotClaim, joined by "; ">
```

* the first line's three fields are interpolated as text, so a Kind
  missing one prints an empty span rather than an error;
* `<FLAG>` is ` [scope: defaulted -- author declared nothing beyond the modest default]`
  when `scopeDefaulted` is present and neither `false` nor `null`, else
  empty;
* the `naming` line is printed **only** when `naming` is an object with a
  `mode` member; `<DETAIL>` is ` (value <q(naming.value)>)` when
  `naming.value` is a string, else ` (derive <q(naming.derive)>)` when
  `naming.derive` is a string, else empty;
* the `description` line is printed only when `description` is a string;
  every `\n` inside it becomes `\n      ` (newline and six spaces), so a
  multi-line description stays inside the block;
* the `derivedFrom` line is printed only when `derivedFrom` is a string;
* `claims:` and `does NOT claim:` are **always** printed, from
  `epistemicScope.claims` and `epistemicScope.doesNotClaim` (each an
  empty list when absent or not a list), joined by `; `. A Kind with none
  prints the label and nothing after it. Each member prints by its
  member key (§2.6): a string as itself, anything else as `q(v)`.

A Kind admitted before schema-lite v2 carries no `naming`, no
`description` and no `derivedFrom`, and **gains no lines it never
declared**: the block says what the record says, and silence about a
keyword that was not yet in the language is the honest rendering of it.

## 9. Command line, exit codes, trust

### 9.1 Invocation

```
recurse_verify PATH_TO_BUNDLE [--prior PATH]
                              [--posture house|commons]
                              [--trust KEY[=LABEL]]... [--trust-file PATH]
```

Options are parsed **strictly**: `--prior`, `--posture` and
`--trust-file` each take one value, `--trust` may be repeated, and any
other option, a missing value, or a number of positional arguments other
than exactly one is a usage error. One value means **once**: a second
`--prior`, `--posture` or `--trust-file` is a usage error too, never a
silent last-wins — a reader who typed two postures asked two questions,
and the tool answers neither. On a usage error this goes to standard
error and the status is 2:

```
usage: recurse_verify PATH_TO_BUNDLE [--prior PATH_TO_EARLIER_BUNDLE]
                                     [--posture house|commons]
                                     [--trust KEY[=LABEL]]... [--trust-file PATH]
```

**The report quotes the arguments back.** A bundle path appears in the
header line; a `--prior` that could not be read appears in a finding; a
trust file's path appears in three of §9.4's messages. Those are strings
the operator supplied, so two runs of the same bundle from two
directories differ in them and in nothing else. A reader comparing runs
normalises them; the conformance kit does so by replacing the case's
bundle directory with `<bundle>` and the case directory with `<case>`,
everywhere they appear, in standard output and standard error alike
(§11).

### 9.2 Exit codes

| | |
|---|---|
| 0 | the report was printed and there are no findings |
| 1 | the report was printed and there is at least one finding |
| 2 | the input was unusable: the run was refused and **no report was printed** |

**The text, not the exit code, is the verdict.** A wrapper that reduces a
report to a status is discarding the part that carries the meaning.

### 9.3 Trust pins

The verifier has no opinion about which keys matter. It re-derives every
chain to its root and says what the root is; whether that root means
anything is the reader's question, and a pin is how the reader answers it
**for this run**. Nothing about a pin is on the chain, and nothing on the
chain suggests one.

`--trust VALUE` is split on the **first** `=`: no `=` gives
`{key: VALUE}`, one gives `{key: <before>, label: <after>}`. A `--trust`
whose whole value is empty is an error (§9.4).

`--trust-file PATH` reads a JSON **array** of pin objects. The schema is
**closed**: `key` (required, a string), and optionally `label`, `kinds`
(an array of `group/version/Kind`), `notBefore`, `notAfter`. A key nobody
implemented is a reader believing something the tool does not do.

The pins are the file's, followed by the flags'. A key that appears
twice — in either source, or across both — is an error: two pins for one
key with different terms is a reader who has not decided. Because keys
are therefore unique and a pin admits by **equality** on the root, **the
order of the pin list is not observable** and an implementation need not
sort it. `label` is likewise never printed: it is the reader's own
annotation, kept in the closed schema so that writing one is not an
error, and observable only in that a second pin for the same key is a
duplicate whatever its label says.

**A pin admits a chain** iff all three:

1. the chain's **root actor** equals the pin's `key` — by equality, and
   never through succession;
2. the act's Kind path is a member of the pin's `kinds`, when it has one;
   a pin without `kinds`, or whose `kinds` is not an array, covers every
   Kind;
3. the citing event's `ts` is inside the pin's term: `notBefore ≤ ts`
   and `ts ≤ notAfter`, each vacuous when absent. When `ts` is not an
   instant (§2.5), the pin admits only if it declares **neither**
   boundary; when a boundary is present and is not an instant, the pin
   does not admit.

That last clause is written down and is **unreachable** on any bundle: a
pin is only consulted for a chain whose walk succeeded, and the walk
compares the authority's own term against the same `ts` (§4.6.2 clause
4), so a `ts` that is not an instant has already cut the chain. It stays
in the rule because the two comparisons are independent and a later
change to either could reach it.

### 9.4 The refusals (exit 2), verbatim

Each is written to standard error as `recurse_verify: <message>`:

| when | message |
|---|---|
| no `log.jsonl` in the directory — none, a symbolic link, or one that cannot be read (§1) | `no log.jsonl in <bundle> -- not an r5e bundle` |
| `--posture` with any other value | `--posture takes house or commons, got <q(value)>` |
| no `--posture`, and the bundle carries an admitted Badge instance | `this bundle carries an admitted Badge, so --posture house\|commons is required: whether a key acting only under badges is a finding is the reader's judgement, not this tool's` |
| `--trust` with an empty value | `--trust needs a key` |
| a trust file that is not readable | `no trust file at <path>` |
| a trust file that is not JSON | `trust file <path> is not JSON` |
| a trust file that is JSON but not an array | `trust file <path> must be an array of pins` |
| a pin that is not an object | `every trust entry must be an object, got <q(value)>` |
| a pin with no string `key` | `every trust entry needs a string "key"` |
| a pin with a member outside the closed schema | `trust entry carries the undeclared key <q(name)>` — the **first** such member in UTF-8 byte order over that pin's keys |
| a pin whose `kinds` is present and not an array | `a trust entry's "kinds" must be an array of group/version/Kind` |
| the same `key` pinned twice | `<key> is pinned twice; a key is pinned once or not at all` |

Pins are checked in list order and the first failure is reported.

**Which refusal wins.** A reader can get several things wrong at once,
and exactly one is reported, in this order:

1. the **command line** — an unknown option, a missing value, a
   singleton option given twice, or a number of positional arguments
   other than one → the usage text;
2. the **pins** — every `--trust` and the whole `--trust-file`, in the
   order above;
3. the **bundle** — no `log.jsonl`;
4. the **posture** — a value that is not `house` or `commons`, and then a
   bundle that carries an admitted Badge with no `--posture` at all.

The order is the order the answers become knowable: the arguments are
parsed before anything is opened, the pins are the reader's own and need
no bundle, and whether a posture is *required* is a question about the
bundle, which has to be read first.

**`--posture` is required when it matters, and only then.** An admitted
Badge **instance** triggers it; the Badge *Kind* alone does not — a
deployment that has defined the vocabulary and issued nothing has nothing
for a posture to be about. There is no default, because the two readings
of a badge-only person are genuinely different judgements and the tool
must not make one silently. Supplying `--posture` on a bundle with no
Badge is legal and changes only the `reader posture:` span.

`--prior` pointing at nothing is **not** exit 2: it is a finding (§4.3).
The distinction is deliberate — a reader who names a prior export that
this run could not use has been told something about the bundle, and a
refusal would tell them nothing.

## 10. What a conformant verifier must not do

1. **No network.** No socket, no DNS, no fetch — not for a key, not for a
   revocation list, not for a timestamp. The input is a directory. A
   check that needs the world is a check this tool does not make, and it
   goes in the not-checked block instead.
2. **No policy evaluation.** A recorded decision is never re-derived.
   This tool establishes that the policy object a receipt cites is
   present and unaltered; whether evaluating it would yield the recorded
   outcome is a question for an engine, and running one would turn
   "unaltered" into "we agree", which is a different and much weaker
   sentence.
3. **No re-deriving kernel-assigned names.** `content` and `server`
   naming produce names the signed target does not carry. Guessing one
   would invent a fact.
4. **No trust from the bundle.** Pins come from the reader. Succession on
   the chain never extends them (§7.3). A bundle must not be able to
   enlarge the set of keys its reader trusts.
5. **No clock.** Nothing is compared against "now": terms are compared
   against the `ts` the chain recorded. A verifier whose answer differs
   on Tuesday from Monday is not a verifier.
6. **No stopping.** Every input produces a report or one of §9.4's
   refusals. A bundle is a file somebody handed the reader, and a tool
   that crashes on it has told the reader nothing about it — which is
   strictly worse than a report full of findings. The one thing a run
   may fail to finish for is the machine: an implementation that cannot
   complete for lack of memory or disk exits 2 with a line beginning
   `recurse_verify:` on standard error, and the kit cannot test that and
   does not try. A segment past §1.1's nesting bound is not such a case
   — it is declined into a placeholder, and the run goes on.
7. **Never `valid`.** The verifier never prints "valid" as a verdict, and
   never reduces its output to a pass/fail badge. It prints what was
   checked and what was not, because its output is what gets pasted into
   the whitepaper, the audit, and the court filing, and the honesty about
   what it cannot establish is what makes what it can establish worth
   anything. **Any fork or wrapper that collapses this output into an
   unqualified pass/fail is nonconformant by that fact alone.**
8. **No silent extension.** A verifier may not add a `checked:` line for
   a check this document does not describe, and may not omit one it
   does. Extra checks are welcome; they belong in an additional tool, or
   in an amendment to this document, and either way they are declared.

## 11. Conformance

`r5e-core/conformance/` is the executable definition. Each case is a
directory holding a bundle, the reader's arguments (`args`, one argument
per line), and the reference verifier's byte-exact standard output
(`expected.txt`), exit status (`exit`) and — for the refusals — its
message (`expected.err`). `conformance/run.sh <verifier-command>` runs a
candidate over every case and prints a table; a single differing byte is
a failure. In this repository `mix conformance` inside `verifier/` is
the same thing, and the reference passes it.

The kit **normalises exactly one kind of thing**: the paths it passed in.
A report quotes its arguments back (§9.1), and those are where the case
happens to live on the runner's disk — so the case's bundle directory
becomes `<bundle>` and the case directory becomes `<case>`, everywhere
they appear, in standard output and standard error alike, in both the
recorded answer and the candidate's. Nothing else is normalised, and in
particular no timestamp, key id or hash is: they are inputs to the report
and a verifier that gets one wrong has got the report wrong. A kit whose
recorded answers hold one machine's directory layout is a kit only that
machine can pass.

Standard output and the exit status are compared exactly. **Standard
error is compared by containment**, and only where a case records one:
the refusal text must appear in it. Standard error is not the report, and
a runtime is entitled to write its own diagnostics there.

One consequence of §3.2 that is easy to get wrong and that the kit
catches: the report is **bytes**. A runtime that transcodes its output
according to the environment's locale will mangle the section signs and
em dashes in a Kind's description under one locale and double-encode them
under another, and the same bundle will then produce two different
reports on two machines.

What passing establishes: **output equality with the reference on this
kit.** It does not establish correctness beyond the kit, it does not
establish that the reference is right, and it does not establish anything
about a bundle no case resembles. It is a floor, and the way to raise it
is to add cases — see `conformance/README.md`.

## Revisions

* **r2 — 2026-09-05.** The clean-room verifiers' eight questions, ruled
  as follows and pinned in `conformance/`: the
  placeholder is the longest valid-UTF-8 prefix of the first 80 bytes
  (§1.1); nesting is bounded at 512 (§1.1, §10.6); a member that is a
  symbolic link or cannot be read is absent (§1, §9.4); a singleton
  option given twice is a usage error (§9.1, §9.4); comparisons on
  `seq` are between integers only (§2.6, §§4.3, 4.6.2, 4.9, 4.10, 7.3);
  an ambiguous succession relation is not walked through (§4.6.2,
  §7.3); set members that are not strings sort and print as `q(v)`
  (§2.6, §§4.5, 4.6.3, 7.3, 8); §4.9 says which indexes are over all
  events and that `casObjectEvent` null is absent; resource exhaustion
  (§10.6). Thirteen kit cases pin the rulings, one directory each.
* **r1 — 2026-09-04 and before.** The document as the kit's 104 cases
  were recorded against; it carried no revision notes.
