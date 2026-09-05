# 04 — Evidence and Disclosure

Stratum 1 — kernel.

## Predicates first-class: the gate may ask; it may never read

Where policy requires satisfaction, it is satisfied by **proof of an
answer**, not surrender of a record. A gate demands a predicate — "cleared
for level 3," "completed ≥ N of procedure Q," "authorized by an entity in
set E" — and the subject's side computes a proof; the verifier learns the
answer and the proof's validity, nothing else. KindDefinitions declare which
predicates their instances can answer ([02](02-kinds-and-admission.md)).

Rationale, stated once so the design pressure is legible: when disclosure is
voluntary and verifiable, silence becomes informative and voluntary
disclosure unravels into de facto mandatory disclosure — no coercion
required. Unraveling cannot be prevented (it is inference), but its blast
radius can be **bounded to the question asked**. Predicates are that bound.
Decisions bind to actions and authority, never to accumulated personal
history; the reputation of *infrastructure* (conformance, uptime, audit
record) is legitimate predicate material; the biography of *persons* is not.

## Read symmetry

Every principal can retrieve and independently verify every record of which
they are the subject. This is the operational line between testimony and
surveillance: a system where the watched can read their own record is the
former. No conformant deployment may grant an operator reads the subject
cannot mirror.

## Scoped keys, not scoped promises

Where an operator (employer, platform, agency) holds decryption rights over
a class of a subject's records, the scope is **cryptographic, not
contractual**: a key that mathematically opens attribute class W, not a
policy document promising restraint. "Work-related" is a key hierarchy or it
is surveillance with paperwork.

## Commit-then-reveal

Disclosure timing is a policy knob; commitment timing is not. Any record may
be **committed now** (hash on the log at T, sealed payload) and **revealed
later** (on schedule, on trigger, or at the owner's choice), with the chain
proving the reveal is byte-identical to what was sealed. This gives
deliberative and sensitive processes accountability without performance:
nothing escapes the record, and nothing can be laundered into it
retroactively. Completeness of the record is the principle; timing is
context.

## Gap legibility

The format must represent **absence as legibly as presence**: an unattested
step, a missing endorsement, a period without a completeness attestation are
first-class, queryable facts — not blank space. The system's differential-
cost goal ([00](00-kernel.md)) depends on this: fraud is forced into gaps,
and the gaps are enumerated, so the auditor's question is always the cheap
one — "why is the only unattested handoff exactly *here*?"

## Erasure

Consent withdrawal and right-to-erasure are implemented by crypto-shredding
detached payloads ([01](01-substrates.md)): integrity of history and
destruction of content, simultaneously, by construction. What cannot be
shredded — the chain's structure — is disclosed honestly as such.
