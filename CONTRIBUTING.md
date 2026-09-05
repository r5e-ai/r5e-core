# Contributing to r5e-core

r5e-core is the protocol: the charter, the specs, the conformance kit, and the reference
verifier. It is Apache-2.0 and there is no contributor license agreement, now or later.
Contributions are accepted under the Developer Certificate of Origin: sign every commit
(`git commit -s`), which adds a `Signed-off-by:` line certifying you wrote the change or
have the right to submit it. A CI job checks it on every merge request.

Every source file you add carries an SPDX header on its first comment line:
`SPDX-License-Identifier: Apache-2.0`. Existing files do not have one — the licence is
stated once in `LICENSE.md` and in `verifier/mix.exs` rather than stamped onto every
file — so a header is required on new files only.

What changes go where. The charter is amended only to strengthen its commitments. The specs
evolve additively: supersede, never rewrite. A spec change ships with the conformance cases
and the verifier change that pin it, and re-recorded golden reports say why in each case's
README. The verifier is the fixed point: a change to what it prints is a change to spec/07
plus a re-record, never one without the other.

How a change is reviewed. A maintainer reviews it, and one independent reviewer (a person or
a model that did not write it) attacks it under two lenses: literally, for technical claims;
for intended purpose, for charter principles. The record of that review is kept with the
change. Recurse's own admission pipeline will carry contributions once the project's release
chain is public; this file will say when that changes.

Issues, questions, and forks are welcome without any of the above.
