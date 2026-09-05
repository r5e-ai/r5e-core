# Governance

## The one rule: authority equals change-cost

Every document and contract in the r5e project sits in a stratum, and its
stratum tells you two things at once: **how hard it is to change** and **how
much to trust it**. These are the same axis on purpose. A reader — human or
agent — never has to guess whether a confident document is current: its
location declares its authority.

| Stratum | Contents | Change discipline |
|---|---|---|
| 0 — Entrenched | `CHARTER.md` | Amendable only to strengthen its commitments. Never to weaken. |
| 1 — Kernel | `spec/` (the meta-API) | Hardest admission chain. Additive evolution; supersede, never rewrite. Think: changing the kernel. |
| 2 — Binding | `conformance/`, `verifier/` | Track the spec. Changes require spec justification. |
| 3 — Fluid | everything else, and all downstream repos | Normal cadence. Derived from above; says so. |

Documents in lower strata may cite upward. Nothing in a lower stratum may
contradict a higher one; a contradiction is a bug in the lower document,
always.

## The scope rule for core

> **Core contains exactly what core needs to admit its own next version.
> Nothing else.**

Admitting a change to core requires: an identity to propose it, a claim to
carry it, an authority to authorize it, a record that it happened, an
admission decision with independent review, and a minimal workflow-state to
sequence proposal → review → decision → publication. Those primitives are in
scope. Anything not required by that loop — orchestration strategies,
decomposition, harnesses, agents, products — is an extension, however
important it is. The reference extension is
[`r5e-recurse`](../r5e-recurse/).

To argue something into core, show that the self-hosting loop breaks
without it. That is the entire argument that will be accepted.

## Self-hosting and the bootstrap

Once a conformant implementation runs, changes to core travel through r5e
itself: proposed as artifacts, reviewed independently, admitted under policy,
landed on the append-only record. Nothing about r5e gets to skip r5e.

Before that point, the steward maintains core by hand, and every pre-self-
hosting change is understood as provisional in one specific sense: the
running system's earliest acts include re-admitting the founding documents
through the pipeline they describe.

## The anti-capture layer

A license cannot keep a protocol honest. Three instruments do:

1. **Trademark.** *Recurse* and *r5e* name only conformant implementations.
2. **Conformance.** The suite in `conformance/` is the executable definition
   of the name. An implementation earns it only by passing.
3. **The Charter.** Trademark and conformance are bound to it. Weakening it
   is not amendment; it is exit.

The predictable pressure will not come from hostile forks — forks are legally
free and simply unnamed. It will come politely, through the customer
pipeline, one reasonable-sounding feature at a time: custodied keys for
convenience, asymmetric read for analytics, biography-gating for risk. The
conformance suite exists to make refusing these a matter of record rather
than a matter of willpower.

## Licensing (per ADR-0004)

- **This repository** (charter, meta-API, conformance, verifier): Apache-2.0.
  Permissive is how a format becomes a standard; rivals implementing this
  surface is success, not leakage.
- **`r5e-kernel`** (the reference implementation: the gate, the substrates,
  the meta-API) and **`r5e-recurse`** (the reference extension built on it):
  AGPLv3. The network clause closes the closed-SaaS loophole.
- **Commercial/sustaining layer** (managed hosting, compliance packs,
  operated transparency log): proprietary, downstream, and never required
  for verification.
