# 01 — The Three Substrates

Stratum 1 — kernel. Every piece of state in an r5e system belongs to exactly
one substrate. A Kind that cannot say which substrate it lives on is
malformed.

## 1. Resource Graph — mutable, declarative, reconciled

Desired and observed state, spec/status pattern. Resources are the only
mutable substrate, and their mutability is disciplined: **spec** is written
through admission; **status** is written only by reconcilers, which are
subordinate plumbing — stateless status-writers, never decision-makers.

**Refs-first — normative.** The stored form of a resource is minimal: refs
and deltas, never materialized copies of inherited or referenced state. A
hydrated copy without lineage is a fork of the truth; the moment its source
changes it becomes a contradiction the system cannot see. Therefore:

- Reads take a resolution level: `refs-only` (default) | `card` | `deep`.
  `card` returns a projection (discovery-card shape); `deep` returns a
  computed hydration.
- Effective state (inherited policy, resolved authority) is **recomputed by
  walking refs**, and the walk is itself checkable — an auditor derives the
  same effective state from the same refs.
- Caching derived views is legitimate **only** as content-addressed
  artifacts carrying lineage: "computed from A, B, C at T." A copy without
  lineage is a bug, categorically.

## 2. Event Log — immutable, append-only, hash-chained

What happened, in order. Not a resource; never mutable; no one's to edit.

- Hash-chained with periodic signed checkpoint roots; inclusion and
  consistency proofs in the RFC 9162 style, verifiable offline.
- **Append and supersede, never rewrite.** Correction is a new event that
  demotes its predecessor. Nothing is deleted; resolved history is pruned
  only by demotion, never the dissonant record. (The pruner knows history,
  not truth.)
- **Completeness is provable relative to the log**: one can prove an event
  is absent from the record. Absence *from the world* is never provable —
  that gap is handled by attested absence
  ([03](03-identity-and-delegation.md)) and validity-gating: acts of
  governed authority that do not appear on the log are not valid acts.

## 3. CAS — content-addressed, immutable artifacts

Payloads, documents, derived views, media — anything with content worth
referencing. The address is the hash; the hash is the identity.

- **Detached payloads — normative.** Logs and resources carry hashes;
  payload bytes live in controlled storage chosen by the payload's owner.
  Erasure and consent-withdrawal are implemented as key destruction or
  payload deletion (crypto-shredding): the chain keeps its integrity while
  the content becomes unrecoverable. Append-only history and
  right-to-erasure coexist by construction.
- Artifacts carry lineage (`producerRef`, inputs, tool/harness identity) so
  that "what produced this?" is a walk, not an investigation.

## Structure leakage — honesty requirement

Even with every payload encrypted or detached, the chain's **shape** —
timestamps, frequency, Kind types, counterparties — is data. Implementations
must not claim payload protection implies pattern protection. Conformant
documentation states what the chain's structure reveals; deployments that
need structural privacy must pad, batch, or aggregate, and say so.
