# Test families that are named and not yet executable

Status: 2026-09-02. None of the nine below has a runner. The one executable
suite is the verifier kit in [`../cases/`](../cases/), and
[`../README.md`](../README.md) says what passing it establishes.

The founder's criteria, verbatim intent: *the code is open, the build and
history are as verifiable as the attestations the system emits, and the
subject of every action is as inspectable as the git log.*

1. **Openness by construction** (Charter 1, 6): the implementation's
   source, build provenance, and decision points are inspectable; the
   deployment can produce its own supply-chain attestation.
2. **Independent verification** (Charter 2): every emitted proof verifies
   offline with the stock verifier; no callback, no permission. *The
   verifier kit above is the first half of this family; what is still
   missing is the deployment-side half — that a deployment emits bundles
   the kit's rules apply to.*
3. **Key custody** (Charter 3): self-custody is the paved road. Custodied
   keys are possible, conspicuous, and labeled; a deployment that makes
   admin custody the default fails.
4. **Append-only history** (Charter 4): supersede-never-rewrite enforced;
   inclusion/consistency proofs pass; demote-don't-delete honored.
5. **Epistemic honesty** (Charter 7): every KindDefinition carries an
   epistemic scope — authored, or the modest default, visibly labeled as
   defaulted; verifier output includes scope and assurance labels; no
   tool in the implementation prints an unqualified "valid."
6. **Predicates and read symmetry** (Charter 8): gates satisfiable by
   predicate proof; no operator read surface that the subject cannot
   mirror; no first-class biography-aggregation query over persons.
7. **Requests are acts**: disclosure demands, policy changes, denials are
   themselves admitted and recorded.
8. **Recourse provisioning**: every principal holds anonymous-credentialed
   report capability; issuance is attested.
9. **Self-hosting**: a change to a core-group Kind travels the same
   admission pipeline as any other artifact. There is no back door, and
   the suite proves it by trying the back doors.

## Deployment requirements

The charter disqualifies default admin key custody, asymmetric read,
dragnet-by-person primitives, and gating on personal history. The verifier
kit does not mechanically establish these deployment properties; they belong
to the dedicated families listed above.
