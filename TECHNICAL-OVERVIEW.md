# Recurse — Technical Overview

> For the reader who finished [RECURSE.md](RECURSE.md) and asked "okay, but what does it
> *do*, and *how*?" Status labels are honest: **shipped** runs today in the
> kernel or enterprise code; **built** exists in the enterprise codebase and
> is being ported; **designed** is spec'd, not yet implemented. The specs
> (`r5e-core/spec/00–04`) are normative; this is the tour.

## The shape of the system

One gate, three substrates, one verifier.

```
act ──▶ admission gate ──▶ [ resource graph | event log | CAS ] ──▶ export ──▶ recurse_verify
        authenticate                                                            (offline)
        authorize
        validate
        record  ◀── denials land here too
        admit
```

Everything enters through the gate — including the vocabulary the gate uses
and the protocol's own changes. The record is a side effect of admission,
never a report written afterward.

## The receipt

Every admitted act produces a receipt: a JSON body carrying actor, authority,
subject, rule, and outcome, wrapped in a **DSSE envelope** (ITE-5 pre-
authentication encoding) and signed with **ed25519**. Key IDs are
`sha256(pubkey)` — enforced, not advisory — so a receipt names its signer in a
way you can recompute. Receipts speak in *claims, attestations, and evidence*,
never "truth": each carries an **assurance label** (rung 1, `observed`, today;
gateway-governed and enforced rungs are built in enterprise; externally-
attested is designed) and the epistemic scope of its Kind. *Shipped.*

## The ledger

Receipts land on an **append-only, hash-chained event log**. Over the event
hashes sits an **RFC 9162 Merkle tree**; checkpoints are **signed tree heads**
(STH: `{treeSize, merkleRoot, chainHead}`, DSSE-signed by the node key).
Inclusion proofs (`/proof/inclusion?seq=N`) show one event is in the tree;
consistency proofs (`/proof/consistency?from=N&to=M`) show a later tree
extends an earlier one with nothing rewritten or truncated. State rebuilds by
log replay. *Shipped; exhaustive consistency tests for all (m, n) ≤ 32 against
an independent reference.*

## The substrates

- **Resource graph** — refs-first storage: objects hold references, and
  *hydration is a computed view* that carries its lineage (`resolution=
  refs-only|card|deep`). The stored form never bloats; the deep view is
  derived on request. *Shipped in the kernel slice.*
- **Event log** — above.
- **CAS** — content-addressed payloads; the hash is the identity; large or
  sensitive contents live detached from the ledger, referenced by hash.
  Crypto-shredding of contents (delete the key, the record of the act
  remains) is designed. *Shipped (CAS); designed (shredding).*

## Admission

Five stages, no exempt path, no exempt actor: **authenticate → authorize →
validate → record → admit.** Two properties matter most:

- **Denial as evidence.** A refusal is recorded *before* any substrate write,
  as a first-class receipt — exportable and verifiable like any admission.
  Requests are acts. *Shipped.*
- **Self-hosting.** `KindDefinition` — the Kind that defines Kinds — is
  admitted through the same pipeline at bootstrap. Vocabulary enters through
  the front door. The charter's genesis is this same move: the running
  system's first act is admitting the document that governs it. *Shipped.*

Policy in the kernel slice is `Policy.AllowAll` behind a behaviour seam; the
full engine is **Cedar**, running as a Rust NIF, with byte-precise tool-call
suppression on deny and denial messages that carry an appeal URI. *Built in
enterprise; port scoped.*

## Identity and delegation

Keys are **self-custodied**: first boot generates an ed25519 keypair under
`.r5e/keys/`, mode 0600, and the private key never leaves the directory.
Authentication in the kernel slice is an asserted fingerprint (admissions are
not yet signed by their actors — the verifier prints this as *not checked*,
every run). The full mechanism is **SPIFFE workload identity** plus **RFC
8693 on-behalf-of token exchange**: an agent acting for a person carries a
delegation chain, and authority **narrows monotonically** down that chain — a
child session cannot hold more than its parent granted. Endorsement (an
organization vouching for a key it did not mint), cascading revocation of
endorsements, and attested absence are specified in `spec/03`. *Built
(SPIFFE, OBO broker); designed (endorsement chains).*

## Kinds and epistemic scope

Domains extend Recurse by admitting **Kinds** — schemas with a group,
version, substrate, and, critically, an **epistemic scope**: what an
attestation of this Kind *claims* and what it *must not be read as claiming*.
A Kind whose author omitted the scope gets a modest default and is rendered
`[scope: defaulted]` everywhere it appears. This is principle 7 ("honest
about its limits") pushed into the schema layer, where it cannot be skipped.
*Shipped.*

## The verifier

`recurse_verify` is a standalone escript with one dependency, fully offline.
Given an export bundle (chain + referenced CAS objects + KindDefinitions +
signed tree head + public key), it recomputes the chain, the Merkle root, the
DSSE signature, and the key ID. Given two bundles (`--prior`), it proves
append-only extension by RFC 9162 consistency — and the prior STH must itself
verify. Its output doctrine: **it never prints a bare "valid."** Every run
enumerates *checked*, *findings*, *epistemic scope*, and *not checked* — and
the not-checked list (actor signatures, endorsement chains, split-view
detection) is code, not disclaimer prose. The kernel depends on the verifier
package, never the reverse, so the writer cannot drift from the checker.
*Shipped; 112 tests.*

## What the kernel deliberately does not do yet

Equivocation — serving different tree heads to different audiences — is
detectable only by independent witnesses gossiping STHs; no single verifier
run can substitute for that. Witnessing, actor signatures on admissions, and
endorsement chains are the named gaps, and the verifier names them on every
run. That is the pitch, not the caveat: the system tells the truth about its
own limits in its own output.

## The layer stack

- **r5e-core** — the protocol: charter, governance, specs, conformance, the
  verifier. Apache-2.0. Smallest, hardest to change, foundation-bound.
- **r5e-kernel** — the bootstrap reference implementation: the gate, the
  three substrates, the HTTP meta-API, the four-command heartbeat. AGPLv3.
  Deliberately the smallest thing that can do the job honestly (~900 lines,
  three dependencies, no database), with `SLICE:` markers wherever the full
  mechanism lives elsewhere.
- **Domain systems** — built on the kernel through the same admission move:
  **r5e-enterprise** (policy, governance, and attestation for AI agents:
  Cedar, SPIFFE, the LLM proxy, the audit console — ~105k lines, the port
  source) and **r5e-recurse** (the recursive orchestration layer — graphs,
  tasks, sessions, adversarial review — ports forward from `rai_runtime`).
- **Extensions** — anyone's. First-party-linked or third-party: trusted
  differently, admitted identically.

## Why Elixir/OTP

The runtime was chosen for the problem's shape. A witness layer for agents is
telecom's problem in new clothes: massive fan-in of short-lived sessions,
each needing supervision and a reliable record, on a system never allowed to
lose the log. That is the design brief Erlang was built for. Supervision
trees are lifecycle policy; `gen_statem` is the session state machine;
process mailboxes are per-entity event streams; distribution and partial
failure are table stakes. The hot cryptographic and policy paths — Cedar
evaluation, SPIFFE — run as Rust NIFs; BEAM supervises, native code does the
math.

## Going deeper

- `spec/00-kernel.md` … `spec/04-evidence-and-disclosure.md` — normative.
- `spec/05-kind-schema.md` — the meta-API: constraints, not schemas; the
  three-step move (natural language → construct → invocation).
- `spec/07-verifier.md` and [`conformance/`](conformance/README.md) — what
  "verifies offline" means, executably.
- [LICENSE.md](LICENSE.md) and [GOVERNANCE.md](GOVERNANCE.md) — the license
  line (Apache-2.0 protocol surface, AGPL implementation) and the
  anti-capture layer (trademark + conformance + charter).
