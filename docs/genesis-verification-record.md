# The genesis verification output is a record, not a fixture

`genesis/genesis-verification.real.txt` is **never regenerated.** It is the
verifier's output on the genesis bundle *at genesis time, under the verifier
that existed then* — part of the act, like the receipt beside it. Rewriting it
to match a later verifier would turn a record of what was checked on
2026-09-01 into a claim about what is checked today, and those are different
sentences.

The bundle itself still verifies, with **no findings**, under the current
verifier: `conformance/cases/genesis` records exit status 0 and
`findings:\n  none`, and the kit passes.

What the current verifier prints about that bundle differs from the record in
two ways, reproduced by diffing the two files.

Four lines are added to `checked:` — the three spec 011 requires, and one
(`refs:`) that predates it, from the schema-lite v2 slice that added typed
references:

```
  signatures: 0 of 3 admissions signed and verified with the keys on their payloads; 3 legacy unsigned
  endorsements: 0 chains cited across 0 admissions; 0 resolved to a pinned root; 0 cut
  identities: 0 keys with self profiles; 0 keys acting under badges; 0 keys acting only under badges with no self profile; badge-only keys by declared kind: person 0, agent 0, org 0, instrument 0, service 0, mixed 0; deployment declaration: none; reader posture: not stated
  refs: no typed refs recorded on this chain
```

The not-checked block is reworded and extended. Two lines go:

```
  actor signatures on admissions: actor key fingerprints are asserted at admission, not proven by signature
  endorsement chains (spec/03 -- not implemented in this slice)
```

— the second because it is no longer true, which is the one thing a
not-checked block must never say — and five stand in their place:

```
  admissions are not signed: this bundle carries payloads with no identity member (legacy unsigned), and nothing about those acts is proven by signature; absence does not establish whether these records predate signatures or omitted them
  actor fingerprints are asserted at admission, not proven by signature
  the policy decision itself: a recorded decision is never re-derived -- this verifier runs no policy engine; it establishes that the policy object a receipt cites is present and unaltered, not that evaluating it would yield the recorded outcome
  endorsement and badge terms are compared against timestamps this deployment wrote; sequence order is proven, wall-clock validity is not
  kernel-assigned instance names (content and server naming) are not re-derived from the signed target, which carries no name for them
```

Every number in the added lines is zero or three because the genesis chain
predates signatures entirely: its three admissions carry no `identity` field,
which is exactly what `3 legacy unsigned` says and what the first two
not-checked lines are for. The run reports the absence and nothing more:
that these admissions predate signatures is established here, by the dated
record beside the bundle, not by the verifier.

To see the difference for yourself:

```sh
diff genesis/genesis-verification.real.txt conformance/cases/genesis/expected.txt
```
