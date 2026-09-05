# recurse-verify

The reference offline verifier for an exported r5e bundle. Verification reads
local files and uses no network connection or database; building it requires
fetching its dependency.

## Build and run

A standalone Mix project under [Apache-2.0](../LICENSE), with `jason` as its
only dependency. Requires Elixir 1.19 or later within the 1.x series.
From the repository root, verify the included bundle:

```sh
cd verifier
mix deps.get
mix escript.build          # produces ./recurse_verify
./recurse_verify ../genesis/bundle
mix conformance            # build, then run ../conformance/run.sh
```

Replace `../genesis/bundle` with the bundle directory to examine. The input is a bundle directory — `log.jsonl`, `cas/`, `kinds/`, and
`manifest.json` carrying the DSSE-signed tree head and the public key. Nothing
here opens a socket.

`--prior` takes an earlier export and checks that the current log is an
append-only extension of that signed tree head (RFC 9162 consistency); the
prior head must itself verify. Only the prior manifest's signed head is read
— never the prior bundle's log or objects, so a pass says nothing about
them. Exit status: 0 no findings, 1 findings, 2
unusable input — but the text, not the exit code, is the verdict.

## The spec is normative; this code is the reference

[`../spec/07-verifier.md`](../spec/07-verifier.md) is the **normative**
definition of the bundle this reads, every check it makes in execution order,
the counting rules, the nine identity finding codes and their sort, the
not-checked block, and every byte it prints. Where the two disagree, the spec
wins and this code is what changes.

This page is orientation. It does not restate the checks, because a second
account of them is a second thing to keep true.

[`../conformance/`](../conformance/README.md) records this verifier's
byte-exact output and exit status beside each case.
`mix conformance` runs the escript against all of them and is this
repository's conformance command, so a change that moves a byte of a report has to move
the recorded answers with it, deliberately and in the same commit.

```
104 cases: 104 passed, 0 failed
```

## Two things the reader supplies, and the tool will not guess

**`--posture house|commons`** is **required** whenever the bundle carries an
admitted Badge. A key that acts only under badges and publishes no profile of
its own is unremarkable on a deployment running its own agents behind its own
fence, and is a finding on one that governs people's participation in the
world. Those are different judgements about the same bytes, and there is no
default: the deployment's own `Deployment` declaration is printed beside the
line and decides nothing.

**`--trust KEY[=LABEL]`** (repeatable) and **`--trust-file PATH`** are how a
reader says which root keys mean something *to them*. Nothing on a chain
suggests a pin. Pins **never follow succession**: if a pinned key has been
succeeded, chains rooted at the successor are reported as `root succeeded at
seq n by <key>; not trusted unless pinned`. That is the conservative
direction — succession is a claim made on the bundle being examined, and
letting it extend the reader's own trust would let the bundle enlarge the set
of keys the reader trusts.

The trust-file schema is closed and a duplicate key is unusable input (exit
2), not a merge: two pins for one key with different terms is a reader who has
not decided. The schema, the matching rule and the refusal text are spec/07
§9.3 and §9.4.

## Output doctrine — normative

Read the normative [report format and not-checked block](../spec/07-verifier.md).
Completed reports contain checks, epistemic scope, findings, and a not-checked
block. Unusable inputs can instead produce an error and exit status 2.

The [genesis record](../genesis/genesis-verification.real.txt) preserves the
original report; the [artifact note](../docs/genesis-verification-record.md)
compares it with the reference's later output.

## Reading the code

`recurse_verify.ex` runs the checks in the spec's order. The supporting
modules are `canonical.ex`, `chain.ex`, `merkle.ex`, `dsse.ex`, `instant.ex`,
`value.ex`, `trust.ex`, `authority.ex`, `identity.ex`, `cas.ex`, `cli.ex`.

`r5e-kernel` consumes the verifier package for shared canonical encoding,
chain, Merkle, signature and authority routines. The dependency runs from
kernel to verifier. The conformance kit checks their exported reports against
recorded answers.
