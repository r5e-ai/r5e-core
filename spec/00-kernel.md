# 00 — The Kernel

Stratum 1 — kernel. This document states what the meta-API is and the laws
every other spec document derives from.

## What the meta-API is

The meta-API is the contract by which **anything becomes part of an r5e
system**: a resource, a claim, a policy, an extension, or a change to this
very API. It defines admission — how things enter — and evidence — what
entering leaves behind. It deliberately does not define what work *is*; that
is what extensions are for. A pharmaceutical lab, a legislature, and an agent
orchestrator describe their own domains by extending the Kind system
(see [02](02-kinds-and-admission.md)), and every extension inherits the same
guarantees: admission-gated entry, signed append-only history, verifiable
provenance, declared epistemic scope.

The documents below this one are normative in the order they are numbered:
[01](01-substrates.md) substrates, [02](02-kinds-and-admission.md) Kinds and
admission, [03](03-identity-and-delegation.md) identity and delegation,
[04](04-evidence-and-disclosure.md) evidence and disclosure,
[05](05-kind-schema.md) the schema a KindDefinition is written in,
[06](06-identity.md) the signed request and the authority walk, and
[07](07-verifier.md) the verifier — which is normative *for the verifier's
output*, so where the code and 07 disagree, 07 wins.

## Vocabulary — normative

The protocol speaks in **claims**, **attestations**, **receipts**,
**artifacts**, and **evidence**. It never speaks of *truth*. A chain proves
what was claimed, by whom, in what order, under whose authority — and what
was *not* claimed. The distinction is valid-versus-sound: r5e establishes
validity; soundness always bottoms out at an anchor outside the system —
**physics** (an instrument's manufactured key) or **testimony** (a person
vouching under their own key). r5e is trust plumbing, not trust manufacture:
it propagates trust from anchors through arbitrary depth without leakage or
forgery. Documentation, tooling output, and marketing that credit the system
with more are nonconformant in spirit and, where the verifier is concerned
(see [../verifier/README.md](../verifier/README.md)), in letter.

## The goal function — normative

r5e does not make dishonesty impossible; it makes honesty cheap and
dishonesty expensive and shape-leaving. Design decisions are evaluated
against **differential cost**: does this change subsidize the actor who
wants to be believed and tax the actor who benefits from ambiguity? Fraud is
never prevented in general; it is forced into gaps, and the gaps are
enumerated (see [04](04-evidence-and-disclosure.md)).

## The one law

> **The minimal authoritative thing is what's given; everything richer is
> pulled, on request, with lineage.**

The law appears throughout the protocol wearing different outfits, and any
new design should be checked against it:

- **Storage**: resources are refs and deltas; hydration is a derived view,
  never the stored form ([01](01-substrates.md)).
- **Disclosure**: gates receive proofs of predicates, never records
  ([04](04-evidence-and-disclosure.md)).
- **Transparency**: obligations bind to roles and authority, never to
  biography ([03](03-identity-and-delegation.md)).
- **Timing**: commitments are immediate; reveals may be scheduled
  ([04](04-evidence-and-disclosure.md)).
- **Reading**: readers enter at the top stratum and pull downward only where
  needed.

## Scope of core

Core is the fixed point: the minimal API that can govern changes to itself
(see [GOVERNANCE.md](../GOVERNANCE.md)). The kernel Kind set is accordingly
small — identity, claim/artifact, authority/policy, event, admission, and a
minimal workflow-state — and everything else, including the recursive
problem-solving machinery this protocol was born to govern, is an extension.

## Spec map

- [01 — Substrates](01-substrates.md): resource graph, event log, CAS.
- [02 — Kinds and admission](02-kinds-and-admission.md): the extension
  mechanism, epistemic scope, assurance labels, API groups.
- [03 — Identity and delegation](03-identity-and-delegation.md): atomic
  keys, endorsement, OBO, attested absence.
- [04 — Evidence and disclosure](04-evidence-and-disclosure.md): predicates,
  read symmetry, commit-then-reveal, shredding, gap legibility.
- [05 — The Kind schema](05-kind-schema.md): schema-lite v2 — the normative
  meta-schema for KindDefinitions, the naming modes, references, and the
  seven-stage admission pipeline. Pulled from 02 when you are writing a Kind
  or implementing a gate.
- [06 — Identity](06-identity.md): what an act is signed with and what the
  signature covers; how a key is named; endorsements, badges, succession and
  revocation, and the walk that decides whether an authority is effective;
  what the verifier prints about all of it. Pulled from 03 when you are
  implementing the gate's identity half or reading a chain somebody else
  wrote.
- [07 — The verifier](07-verifier.md): the bundle format, every check in
  execution order, every line of output and the rule that produces it,
  the counting, the not-checked block, the CLI and the exit codes.
  Normative for output: from this document on, a report line no rule
  there describes is a defect. Pulled when you are writing a verifier, or
  reading one's output closely enough to quote it.
