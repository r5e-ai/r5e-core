# 02 — Kinds and Admission

Stratum 1 — kernel. The extension mechanism is the protocol's center of
gravity: r5e deliberately cannot anticipate what a lab, a court, or an agent
fleet needs to attest, so it makes *defining that* a first-class, admitted,
verifiable act.

## API groups

Kinds live in versioned API groups, Kubernetes-style:

- `core.r5e.io/v1` — the kernel Kinds. Core is *just another API group*,
  distinguished only by being the most entrenched.
- `recurse.r5e.io/v1alpha1` — the reference extension (r5e-recurse).
- `<your-domain>/<version>` — anyone's. A pharma lab's procedure, a
  legislature's markup process, an insurer's evidence schema.

Group names are DNS-scoped; versions follow `v1alpha1 → v1beta1 → v1`.
Evolution is additive: a published Kind version is never rewritten, only
superseded. Old receipts verify forever against the version they cite —
backwards compatibility is a property of the design, not a promise.

## The Kind definition — required fields

A KindDefinition is itself an admitted instance (the meta-API admitting new
vocabulary through its own front door). It must declare:

1. **Identity**: group, kind, version.
2. **Substrate**: exactly one of resource / event / artifact.
3. **Naming**: which of the six naming modes decides an instance's name, and
   what re-admitting an existing name does — see [05 §2](05-kind-schema.md).
   Names are not always the caller's to choose: some Kinds are named by their
   content, some by their position, some by the kernel.
4. **Schema**: the structural contract for instances
   ([05 §3](05-kind-schema.md) is the normative meta-schema — every keyword
   it defines is enforced, and nothing a KindDefinition declares is
   accepted-but-ignored).
5. **Epistemic scope — always present, never demanded.** Two fields, in
   plain language, surfaced by every conformant verifier:
   - `claims`: what an attestation of this Kind establishes.
   - `doesNotClaim`: what it must not be read as establishing.

   A notary stamp works because centuries settled what it does and does not
   assert. A new attestation Kind has no such settlement, so it carries its
   own. But authoring one is never required: an omitted scope receives the
   **modest default** — *"attestations of this Kind claim only: signed by
   author, matching schema; nothing else"* — and is labeled
   `scope: defaulted` wherever it is displayed. Writing a scope is not a
   toll; it is how a Kind's evidence comes to mean more than a signed blob.
   The friction is zero and the honesty is total, in both directions.
6. **Answerable predicates** (may be empty): the questions instances of this
   Kind can prove answers to without disclosure of the record
   (see [04](04-evidence-and-disclosure.md)). Extensions define not just
   their schema but what their evidence can be *asked*.

It may also declare a **description**: plain language, carried by the Kind
wherever it is displayed and by every conformant verifier.

A second definition with the same identity is denied unless it is
byte-identical: a published Kind version is never rewritten.

**Envelope fields.** Some things a caller submits are *about* the act rather
than part of what is admitted, and are recorded beside the spec rather than
inside it — so the authored bytes stay the admitted bytes and their content
address is unchanged. `derivedFrom` is one: the address of the
natural-language document a definition was derived from
([05 §1](05-kind-schema.md)).

## Admission

Admission is the single gate through which anything enters any substrate.
The pipeline: **authenticate → validateStructure → resolve → authorize
(policy, at admission, never merely after the fact) → validateConstraints →
record (event log) → admit (substrate write)**. There is no exempt path and
no exempt actor: reconcilers, stewards, and the core's own evolution enter
here or not at all.

Validation is in two halves for a reason. `validateStructure` establishes
that the request is the shape it claims — which Kind, what types, what may
be a reference — and settles the instance's name; `resolve` then looks up
every reference the spec makes, reading only, writing nothing, so that
**policy decides on a request whose references have been established and
whose constraints have not yet been judged**. A reference that does not
resolve is a denial at `resolve`, naming the pointer and what was found; a
policy that refuses never reaches the constraint checks at all. Denial
reasons name the stage, and those seven names are part of the contract.

The stages, the meta-schema they enforce, and the resolution manifest
`resolve` produces are specified in [05](05-kind-schema.md).

Two consequences worth naming:

- **Validity-gating.** For any authority governed by an r5e deployment, an
  act that does not pass admission is not a concealed act — it is *not an
  act*. Form is constitutive, as it always was for seals and signatures; the
  form is now verifiable.
- **Requests are acts.** A demand for disclosure, a policy change, an
  admission denial — each is itself admitted and recorded. Over-asking
  leaves a trail. Watching is visible in the same substrate as working.
  An unattributable request — one with no valid signature — is not an act;
  every attributable request, admitted or refused, is.

## Assurance labels

Every receipt carries an assurance label declaring *how much* of the action
the system could see — from `observed` (traffic passed by) through
`gateway-governed`, `gateway-enforced`, `harness-attested`,
`runtime-isolated`, to `externally-attested` (anchored beyond the deployment,
e.g. instrument keys or transparency-log witnesses). The ladder is ordered;
labels are not interchangeable, and a conformant verifier reports the label,
not just chain integrity. This is the epistemic-scope discipline applied to
the system's own visibility.
