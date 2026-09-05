# Verifier evidence documentation audit — 2026-09-04

Scope: the release candidate under `oss-release/r5e-core`. This table records
the contradictions found before the denial/upstream evidence documentation
was updated; protocol changes are specified separately in spec/07.

| Page | Claim inspected | Finding | Evidence and change |
|---|---|---|---|
| Root README, status | The conformance count belonged to the earlier dated finished state | Stale after new evidence cases | Dated the release candidate status; `mix conformance` checks the displayed result |
| Verifier README, reading code | Fixed implementation line/module counts | Stale after verifier changes | Removed moving line counts; source module list includes CAS |
| Conformance README | The suite is finished | Stronger than the bounded checks establish | Names the dated runnable suite and its check |
| Conformance case reference | Earlier unaffected reports stay unchanged | Needed a separate later change record | The denial update changes existing reports only by two conditional lines; existing exit codes/findings stay unchanged |

| Check in this workspace | Result |
|---|---|
| Standalone verifier tests | 21 passed |
| Conformance cases | 104 passed |
| Changed historical genesis paths | None |

The fixture generators separate evidence construction from expected-output
recording. New inputs are synthetic probes made with public golden test keys;
their descriptions do not claim a real policy execution.
