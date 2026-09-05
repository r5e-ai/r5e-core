# Conformance

Stratum 2 — binding. This suite is the executable half of the specs: what an
implementation must produce, recorded so that anyone can put a candidate to it
offline, without asking us.

As of 2026-09-04, the runnable suite is the verifier conformance kit
under [`cases/`](cases/), checked by `mix conformance`. The nine further families the charter's criteria
call for are named and have no runner —
[docs/planned-families.md](docs/planned-families.md) lists them and says so.

## The verifier kit

> A trust system you cannot check is dead on arrival, and a checker only one
> implementation exists of is a checker nobody can check.

`cases/` is the executable half of
[`../spec/07-verifier.md`](../spec/07-verifier.md), which is the normative
definition of what a verifier reads and what it prints. A stranger given only
those two artifacts — no Elixir, no repository access, no conversation with us
— can write a verifier in any language and find out whether it agrees with
ours, byte for byte.

Build the reference using the [verifier instructions](../verifier/README.md),
then run from this directory:

```sh
./run.sh ../verifier/recurse_verify
```

To test a candidate, replace the reference path with its command and any
arguments, such as a Python interpreter followed by the candidate script.

The command is invoked once per case as

```
<verifier-command> <abs>/cases/<case>/bundle <the case's args>
```

and the runner prints a table and exits non-zero if any case differs. In this
repository the same thing is `mix conformance` inside `verifier/`, which builds
the escript first. The expected successful result is:

```
117 cases: 117 passed, 0 failed
```

A case is a directory holding the bundle, the arguments, the reference's
byte-exact standard output, its exit status, and a one-paragraph `README`
saying what the case proves. [docs/cases.md](docs/cases.md) has the layout,
what is and is not normalised, where the cases came from, and how to add one.

Thirteen cases were added on 2026-09-05 with spec/07 revision r2 — the
clean-room verifiers' eight questions, ruled in spec/07's r2 revision note and
pinned here, one family per ruling:

* a malformed line that is not valid UTF-8 — `a-log-line-that-is-not-utf8`,
  `a-malformed-line-cut-inside-a-character`,
  `a-malformed-line-of-exactly-eighty-bytes`;
* the nesting bound — `a-log-line-at-the-nesting-bound`,
  `a-log-line-past-the-nesting-bound`;
* a bundle member that is a symbolic link — `a-log-that-is-a-symbolic-link`,
  `a-manifest-that-is-a-symbolic-link`, `a-cas-object-that-is-a-symbolic-link`
  (committed as links; check the kit out on a filesystem that keeps them);
* a singleton flag given twice — `a-posture-given-twice`;
* a `seq` that is not an integer — `an-authority-event-whose-seq-is-a-string`;
* two live successions into one key —
  `a-successor-named-by-two-live-successions`;
* set members that are not strings — `an-actor-id-that-is-an-object`,
  `a-scope-claim-that-is-an-object`.

## What passing establishes, and what it does not

Passing establishes **output equality with the reference on this kit**.

It does **not** establish correctness beyond the kit; it does not establish
that the reference is right; it does not establish anything about a bundle no
case resembles; and it says nothing about a deployment — this suite tests a
*verifier*, not a system. It is a floor. The way to raise it is to add cases,
and the way to raise it past verifiers is the families in
[docs/planned-families.md](docs/planned-families.md).

So the kit binds a narrower name than the whole suite one day will: an
implementation whose verifier disagrees with the reference on any case here is
not conformant. An implementation that agrees has cleared this floor and
nothing above it.

## What the suite refuses

The charter's deployment requirements extend beyond this verifier kit.
[Planned families](docs/planned-families.md) identifies those requirements and
the dedicated runners that remain absent as of its dated status. Passing this
kit does not establish that a deployment meets them.

## Licence

Everything in this repository is Apache-2.0 (ADR-0004: the protocol surface,
the charter, the verifier and this suite are the permissive tier; the
reference kernel is AGPL and lives elsewhere). That covers
`../spec/07-verifier.md`, this directory, and `../verifier/`. The kit is meant
to be copied, vendored and run by people writing competing implementations,
including commercial ones, and the licence is chosen so that nothing about
that needs asking.
