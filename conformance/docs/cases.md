# The verifier kit, in detail

Reference for `../cases/`. The normative text is
[`../../spec/07-verifier.md`](../../spec/07-verifier.md); this page describes
the kit's mechanics only.

### What is compared

* **standard output**, byte for byte, after one kind of normalisation:
  **the paths the runner passed in**. A report quotes its arguments back
  — the bundle in the header line, a `--prior` that could not be read, a
  trust file in a refusal — and those are where the case happens to live
  on the runner's disk. So `<case>/bundle` becomes `<bundle>` and the
  case directory becomes `<case>`, everywhere they appear, in standard
  output and standard error alike. Nothing else is normalised, and in
  particular **no timestamp, key id or hash is**. Those are inputs to the
  report, and a verifier that gets one wrong has got the report wrong.

  This is why the kit runs anywhere: copy `conformance/` to another
  machine, run it there, and the recorded answers still hold. A kit whose
  answers held one directory layout would be a kit only one machine could
  pass, which is not a conformance suite.
* **the exit status**, exactly: `0` no findings, `1` findings, `2`
  unusable input.
* **standard error**, by containment, and only for the cases that record
  one: each line of `expected.err` must appear in it. Standard error is
  not the report, and a runtime is entitled to write its own diagnostics
  there — the reference escript does, on some Erlang versions. The
  recorded lines are the ones the verifier writes as its own, recognised
  by the two prefixes spec/07 §9 gives them: `recurse_verify: ` and
  `usage: `.

### A case

```
cases/<name>/
  bundle/        the bundle, exactly as some deployment exported it
  prior/         an earlier export of the same chain (only where --prior is used)
  trust.json     the reader's pins (only where --trust-file is used)
  outside/       what a symbolic-link case keeps beside the bundle: the real
                 bytes its link points at, which the bundle must not reach
  args           one command-line argument per line; %case% is the case directory
  expected.txt   the reference's standard output, byte for byte
  expected.err   its refusal text, for the exit-2 cases
  exit           the expected exit status
  README         one paragraph: what this case proves
```

`args` is one argument per line so that an argument may contain a space,
or be empty — `--trust` with an empty value is one of the cases, and
there is no way to write that with shell word splitting.

### Where the cases come from

Four sources, and the kit says which is which in each case's `README`:

1. **The genesis bundle** (`cases/genesis`), copied out of
   [`../../genesis/bundle`](../../genesis/) and never modified. Its expected
   output is the **current** verifier's, which is deliberately not the
   same text as `../genesis/genesis-verification.real.txt`: that file is
   the output at genesis time under the verifier that existed then, is a
   record rather than a fixture, and is never regenerated. `../../docs/genesis-verification-record.md`
   lists the lines the two differ by.
2. **The three golden chains** — a fresh bootstrap chain, a working
   chain, and a legacy chain transitioned forward — whose whole reports
   are also frozen and reviewed line by line on the producing side
   (`r5e-kernel/test/vectors/reports/`). A candidate that matches these
   matches a report a human has read.
3. **A generated corpus**: every conformance vector in
   `r5e-kernel/test/vectors/**` whose run ends in an exportable chain was
   exported as a bundle and put to the reference verifier, and the
   distinct reports were kept — every distinct finding, every distinct
   not-checked combination, every distinct `checked:` line template, and
   every exit status. Cases whose bundle was **edited** or into which an
   unauthenticated event was **injected** are the ones that prove a
   verifier *finds* things; a kernel would never write them, and a
   reader is handed bundles a kernel did not write.

4. **Bundles nobody's kernel wrote**, hand-built from the ones above, in
   three families:

   * **crude edits** — a log line that is not JSON, an event carrying a
     float, a payload rewritten in place, a payload whose `actor` is a
     string. These exist to prove the one thing §10 of the spec insists
     on: **a verifier always terminates with a report.** A tool that
     crashes on a hostile bundle has told the reader nothing about it,
     which is strictly worse than a report full of findings.
   * **a forging node** — a payload rewritten, re-addressed, the chain
     relinked and the checkpoint re-signed with the node key. These are
     the cases that reach the findings a crude edit cannot: a lone
     `signature:`, a lone `projection:`, a `stale-shape` in a context
     slot, a validly signed request whose bytes are not canonical, an
     ed25519 pre-check. A payload that no longer hashes to its address is
     not read at all (§1.6), so a producer who can re-hash and re-sign is
     the only producer those findings are about.
   * **the checkpoint's other shapes** — no manifest, an unsigned
     placeholder, a signed pre-Merkle head, no public key, a malformed
     root, a prior whose key id does not match, and an empty log.

Plus the flag-only cases: every refusal in spec/07 §9.4, and two that
carry more than one fault at once so that the order in which refusals are
decided is fixed rather than implied.

### Adding a case

A case is a directory; nothing generates one at test time. To add one:

1. Put the bundle at `cases/<name>/bundle/`. If it came from a kernel
   vector, the generator is
   `R5E_EXPORT_CORPUS=<dir> MIX_ENV=test mix test test/vectors_test.exs`
   in `r5e-kernel`, which writes every vector's exported bundle and the
   reader's arguments beside it; copy the one you want. It writes no
   expected output on purpose — the kit's question and the kit's answer
   must not come from one command.
2. Write `args` (if any) and a one-paragraph `README` saying what the
   case proves. A case whose README cannot say that is a case that
   proves nothing.
3. Record the answer with the reference, at a stated commit:
   `./run.sh --record ../verifier/recurse_verify   # from conformance/`. Recording rewrites
   **every** case, so read the diff: a case you did not touch that moved
   is either a verifier change you meant or a defect you have just
   found.
4. Run `./run.sh ../verifier/recurse_verify` and check the table.

If the change to the verifier was intentional, `../../spec/07-verifier.md`
changes in the same commit. From that spec on, **the spec wins**: no
report line may be produced by a rule that is not written there.


### Release safety additions (2026-09-04)

The first release safety update added cases covering empty request signatures, signer
key substitution, an actor who is not signer 1, and non-object log values
(`null`, array, integer). Their deterministic builder is
`build/release_safety.exs`; from `verifier/`, run:

```sh
mix run ../conformance/build/release_safety.exs
```

It checks or creates the fixture bytes and does not record expected reports.
It also checks the repaired small-order and noncanonical-key fixtures: their
labels now derive from their key bytes so the Ed25519 prechecks remain
observable after signer binding was added. The generator uses only public
golden test seeds, never genesis or deployment keys.

Three existing expected reports intentionally changed: the malformed actor
case now has a signature-binding finding and one fewer verified admission;
the two curve-profile cases name their actual test keys (and count a second
recorded actor). Their signature counts and failure category stay the same.
At that step, all other existing reports, including genesis, remained byte-identical.

### Denial and upstream evidence checks (2026-09-04)

| Verification | Result |
|---|---|
| Conformance cases | 104 |
| New denial, upstream and checkpoint cases | 10 |
| Existing reports gaining denial checks | 16 |

The existing reports gain a denial-signatures checked line and a
node-reported-rejection disclosure. Their existing findings and exit codes
do not change; genesis is unchanged.

`build/denial_upstream_cases.exs` creates or checks the synthetic inputs from
public golden keys. It does not record expected output or run a policy engine.
From `verifier/`:

```sh
mix run ../conformance/build/denial_upstream_cases.exs
```

The specified checks and report ordering are in spec/07 §§4.6.1a and 4.7.1.

### The legacy not-checked line re-recorded (2026-09-05)

Three cases were re-recorded — `genesis`,
`golden-a-legacy-chain-transitioned`, and
`a-legacy-chain-prints-the-two-identity-not-checked-lines` — and each says
why in its own `README`. The first legacy identity not-checked line asserted
that the unsigned payloads had been "admitted before spec 011", which is a
provenance claim: `U` counts the absence of the `identity` member and
nothing else (spec/07 §5), so the run cannot tell a chain that predates
signatures from one a producer stripped them out of. The line now reports
the absence and carries the same clause the denial disclosure carries
(spec/07 §4.6.1a). No other case moved, no exit status changed, and no
finding was added or removed; those three cases are the only ones in the kit
with `U > 0`.

### spec/07 r2 — the clean-room verifiers' eight questions (2026-09-05)

| Verification | Result |
|---|---|
| Conformance cases | 117 |
| New cases | 13 |
| Existing reports that moved | 0 |

Thirteen cases pin the rulings of spec/07 r2 (one family per ruling, listed
in [`../README.md`](../README.md)). `build/spec07_r2_cases.exs` creates or
checks their bytes — the log-only inputs, the three link cases, the flag
case, and the three rebuilt chains, which are re-signed with the public
golden node seed. It records no expected output. From `verifier/`:

```sh
mix run ../conformance/build/spec07_r2_cases.exs
```

Each expected report was recorded from the corrected reference and then
read against the ruling it pins; every `README` names the ruling and the
report line that shows it. The three link cases are **committed as symbolic
links** (`../outside/…`, relative), and the runner reads them on the
filesystem as checked out: a checkout that turns links into files, or a
copy made with a tool that follows them, makes those three cases pass for
the wrong reason.
