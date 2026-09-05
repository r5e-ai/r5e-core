# The Recurse Charter

This is the document that says what Recurse is, and what it must never be
allowed to become. Code changes. Implementations come and go. This does not.

## What Recurse is

Recurse is a way to prove what happened when no one was watching.

An action is taken — by a person, by an agent, by an agent acting for a
person — and Recurse produces a record of it that anyone can check: who acted,
under whose authority, on what, and by what rule. The rule runs *before* the
act, so the record is not a report written afterward; it is what the act
leaves behind. No record stands alone: each one links to the one before it,
so what you hold is never just a receipt but a chain of events. A signature
proves a moment. The chain proves a history. Two parties who have never
trusted each other can lay their chains side by side and agree on what
actually happened — and none of it can be quietly changed.

It does this with the same cryptography that already guards git history,
software supply chains, and the movement of money. You are not asked to trust
Recurse, or your cloud provider, or your infrastructure team, or an
administrator. You are asked to trust math that society already trusts with
everything it values — and to check it yourself, any time, offline.

## Why now, and why it has to be done right

Trust used to have a witness. A person did the work, and there was a person
to hold to account. AI removes the witness. Agents now act — write, build,
buy, decide — with no one in the room, at a scale no room could hold. Every
institution we have for accountability assumes a human witness somewhere, and
that assumption just expired everywhere at once. Something has to take the
witness's place. Whatever does becomes the foundation of the age built on top
of it — and foundations are the one thing you cannot fix after the fact.

The same machinery that can replace the witness can be turned the other way.
A system that proves *"I did this, here is my key"* can be rebuilt into one
that says *"you may act only if our key allows it."* The first frees people.
The second cages them. It is the same technology. The direction is a choice,
and it is made in the design, not the marketing.

And make no mistake: this system is coming whether we build it or not. The
age of acting machines will get its system of record and permission. The
only open question is whose hands it serves. So a system like this must
exist, Recurse or not — but a system that takes the witness's seat without
keeping the lines below is not accountability. It is control, dressed as
accountability. That is why this charter is more than a description of
Recurse. It is a test. Hold it against any system that claims to be the
witness. Hold it against ours first.

## What makes something Recurse

An implementation may call itself Recurse only if it keeps every line below.
These are not features. They are the definition.

1. **Nothing hidden.** An implementation is as open as the record it keeps:
   its code, its build, and how it decides are as inspectable as the log it
   asks you to trust. A verifier you cannot read is not a verifier, and you
   cannot run Recurse as a closed box demanding an openness it will not give.
   This is not the enemy of privacy. *Contents* may be encrypted. It is the
   *record* — that something happened, by whom, under whose authority — that
   stays open.

2. **Anyone can verify.** Every proof stands on its own: checkable by anyone,
   offline, with ordinary tools, needing no permission and no connection back
   to us. Trust you have to request is not trust.

3. **Your key is yours.** An identity is not granted by a platform and cannot
   be revoked by one. Whoever did the work signs for it. An authority may
   *endorse* a key — "we recognize this key belongs to this principal," the
   way a state signs a license — and may withdraw that endorsement. It may
   never withdraw the key, the identity, or the history behind it. A key
   minted *for* you was never *yours*. And Recurse does not decide who may be
   a principal: a principal is whatever holds its own key and answers for its
   own work — a person, an organization, an agent. An issued credential — an
   employee's badge, an agent's team credential — is a badge, not a self: it
   scopes work done in the issuer's name, and it can expire. The one who wore
   it, and the history they signed, remain. And when a principal does wrong,
   the answer is to narrow what they may do — take away permissions, revoke
   the badge, refuse the work — never to erase who they are or what they
   did. Jail, not execution: the record of the wrong stays, the person
   stays, and only their reach is cut.

4. **History is append-only, and nobody holds the eraser.** The record can be
   added to and superseded — never silently rewritten — and no single party
   owns it. Its roots are anchored beyond any operator's reach, so no
   administrator can rewrite it and no rogue agent that seizes its own
   monitoring can hide inside it. History that got lucky to survive is not
   history you can govern with. This binds Recurse itself: the protocol's own
   versions are part of the record, superseded and never erased, so what you
   built on stays true after we move on.

5. **Boundaries, not cages.** Recurse enforces policy. That is its first
   working job, and this charter does not apologize for it. A boundary is a
   rule set at your own fence: an organization bounding what its agents may
   do, a person bounding what may be done in their name. A boundary binds in
   *both* directions: where two parties meet, both sets of conditions go on
   the record, and where they conflict the stricter one wins, no matter whose
   it is. Power exempts no one. "Things must be this way" is not a sentence
   Recurse accepts from anyone; the most any party gets to say is "under
   these conditions," and the conditions are attested and unerasable. A cage
   is different: a cage is a rule drawn around someone else's existence by
   whoever minted their key. The difference is checkable — mutual conditions
   are a boundary; one-way rules are a cage.

6. **The police do not mint the keys.** Inside your own house — your
   company, your lab, your family's machines — hold every key: set the
   policies, issue the badges, run the record. But in the commons — wherever
   a system governs people's participation in the world, a bank, a hospital
   network, a public service, a platform that decides who may work or speak
   — the party that enforces the rules must never be the party that issues
   the identities. An agency that can both judge you and cancel your
   existence is not two powers; it is one, unaccountable. Where identity,
   policy, and record collapse into a single hand, that is the thing this
   charter exists to refuse, whatever it calls itself.

## What it will be mistaken for

The systems that will look most like Recurse are the ones it exists to
refuse. Each keeps records. Each signs. Each calls itself accountability.
Each fails at least one line above — and the line it fails is the whole
difference.

- **The score.** A perfect record *of* you, signed by keys that were never
  yours, feeding decisions bound to your history instead of your acts.
  Fails 3 and 5.
- **The badge that is a self.** A "verified identity" issued by a platform,
  and therefore evictable by it — your name, your work, your standing, gone
  when they say so. Fails 3.
- **The audit log the auditor owns.** A record the operator can edit, behind
  a verifier you cannot read, that you may inspect only with their
  permission. Fails 1, 2, and 4.
- **The device that attests you to the vendor.** A root of trust that
  answers to whoever sold it, so that you prove yourself to them and they
  prove nothing to you. Fails 3 and 6.
- **The permission layer.** Every act needs their key's yes; the rules run
  one direction; the conditions can change without a trace. Fails 5 and 6.

Any of these can be built with Recurse's own parts. That is the point: the
parts are not the thing. The lines are.

## The name

*Recurse* and *r5e* name only implementations that keep this charter and pass
conformance. Anything else may speak the protocol, but may not wear the name.

A closed box calling itself Recurse is not a smaller Recurse. It is one of
the systems above, wearing the name.

*(You may call your cluster Kubernetes only if it conforms. You may call your
system Recurse only if it keeps this charter.)*

## What the witness must never become

No system that takes the witness's seat — whoever builds it, whatever it
calls itself — may be allowed to become:

- A way to watch people, rather than a way for people to prove themselves.
- A gate that ranks who is allowed to participate.
- A platform's hold over the people who depend on it.
- An identity you can be evicted from.
- A standard whose meaning belongs to whoever has the most engineers.

Powers and obligations attach to roles and authority. Biography stays with
the person. The witness may make the exercise of power fully legible — the
more power, the more legible — and it may never be turned around to
aggregate the lives of the governed.

These lines are not ours. They belong to everyone the witness watches. Judge
every claimant to the seat against them.

And we take our own test, where it binds hardest: we swear Recurse will never
become any of these. Judge us by it — first.

## The recursive core

Recurse is built the way it asks everything else to be built. A small core
defines how anything is proposed, reviewed, authorized, and recorded — and
then everything, including the core's own evolution, goes through it. A
change to the protocol is admitted exactly like an issue to be worked or a
log to be written: same process, same attestation, same trail. **Nothing
about Recurse gets to skip Recurse.** The running system's first act is to
admit this charter through the pipeline it describes: the system's first
meal is its own birth certificate. How this works, in detail, is in
TECHNICAL-OVERVIEW.md and `spec/`.

## Stewardship

Recurse is held, for now, by its founder — in trust for the people who build
on it, not as property to be spent. The core is the smallest part of Recurse
and deliberately the hardest to change; it is permissively licensed and
intended, from inception, for the keeping of a neutral foundation that no
single commercial interest can capture.

This charter is entrenched. It may be amended only to make these commitments
stronger. It may never be amended to make them weaker. An implementation that
weakens them is not amending Recurse; it has left it.

## Signature

Signed by the steward as the first admitted act on the log this charter
governs. The scope of that signature — what it claims and does not claim —
travels with it in `SIGNING-STATEMENT.md`; the charter's hash and the
signing key's fingerprint are recorded on the chain and verifiable offline
by anyone.
