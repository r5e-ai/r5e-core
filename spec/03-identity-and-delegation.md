# 03 — Identity and Delegation

Stratum 1 — kernel.

## Atomic identity — normative

**Every actor has its own key. There are no umbrella signings, ever.** A
person, an agent, an instrument, an office, a beam — each signs as itself,
and only as itself. Sharing a key is identity destruction: it merges, at
write time and irrecoverably, the very facts any future question of
responsibility will need separated. The chain records authorship at maximum
resolution; how entities *group* responsibility afterward (legally,
operationally, contractually) is interpretation layered on an intact factual
record — never a property of the record itself.

## Endorsement, not impersonation

Delegation is an **endorsement attestation**: a claim *about* another key,
never a sharing *of* identity.

- A person authorizing their on-behalf-of agent signs: "I authorize key K to
  act on my behalf, in scope S, until T." The agent signs its own actions;
  the human signs the delegation; the chain holds both, linked.
- Endorsement chains compose (person → team → agent → sub-session) and
  every link is independently verifiable and independently revocable.
- **Authority narrows monotonically** on the axes the gate enforces — the
  right to issue, the Kinds an authority covers, and its term; free-form
  scope narrowing is a policy obligation the record makes checkable, not a
  kernel guarantee. A delegate can never hold more than its endorser granted
  on those axes; a session cannot self-authorize; revocation cascades by
  sequence down the chain it was granted through.

## Roles and offices

An office (any Kind of held authority) is a resource; holding it is an
endorsement with a term. Two consequences:

- **Obligations bind to the role, never the person.** Every act under the
  authority of an office is attested and readable at the office's declared
  transparency level — and *any interaction where the authority is present
  is an exercise of the office*. The record of the office is permanent; the
  obligation to generate it ends with tenure. Records are forever;
  obligations are tenured.
- **Transparency scales with authority.** The dial is set per Kind of
  authority, not per human. Aggregation over the exercise of power is the
  system working; aggregation over the lives of the governed is the thing
  the Charter forbids.

## Attested absence — staking the null

No system proves that an unrecorded event never happened. r5e instead makes
absence claimable: a principal (typically an office) periodically signs a
**completeness attestation** — "this record is the totality of my
[declared-scope] interactions for this period." The claim is timestamped and
staked against the signer's key. A later-discovered omission is then not
ambient suspicion but the breach of a specific, dated, signed claim.
Combined with validity-gating (unadmitted acts of governed authority are
void) and log-completeness proofs (absence *from the record* is provable),
this is the protocol's full answer to the null hypothesis — and the honest
statement of its limit.

## Recourse credentials

A conformant deployment provisions every principal — human and agent — with
the ability to make **anonymous, credentialed reports**: proofs of the form
"a member of population P attests X" that identify the population without
identifying the member (group/ring-signature family). Issuance is an
attested act, so failing to provision is legible nonconformance, and
flooding requires minting principals, which leaves a minting trail. Recourse
is not a feature of the deployment's goodwill; it is a condition of the
name.
