# Recurse

> The plain-language document. For the vows, read [the Charter](CHARTER.md). For how it
> works under the hood, read [TECHNICAL-OVERVIEW.md](TECHNICAL-OVERVIEW.md).

## What it is

Recurse is a system for doing work you can prove.

Not work you describe afterward — work that leaves proof behind *as it
happens*: who did it, under whose authority, by what rule, in what order, in a
form anyone can check without trusting you, us, or the company that ran the
machine. It does three jobs, and they are one mechanism:

- **It gates.** Before an action happens, the rule runs. An agent may not
  touch production; a person may not approve their own change; this key may
  act for that team, within these limits. If the rule says no, nothing
  happens — and the *no* is recorded too.
- **It records.** Every action that passes the gate leaves a receipt: signed,
  linked to the receipt before it, impossible to quietly edit. The record is
  not a log someone remembers to write. It is what the action leaves behind.
- **It proves.** Anyone holding the receipts can verify them — offline, with a
  small tool, no account, no permission from anyone. The proof stands on its
  own.

That covers a lot of ground on purpose. An AI agent writing code, a lab
instrument logging a run, a contractor certifying that a human signed off, a
change to Recurse itself — all the same shape: an act, a rule, a receipt, a
chain, a check.

## How it works, in plain terms

Picture a small office with one very honest clerk at the door.

You tell the clerk what kinds of things exist here — "in this office there
are *Notes*, and every Note must have a title." Even that statement goes
through the clerk: it is stamped, numbered, and filed as the first entry in
the ledger. The vocabulary of the office is on the record before the office
opens.

Now someone brings a Note. The clerk checks: who are you (your key — which
you made yourself and keep yourself), are you allowed (the rule), is this a
proper Note (the shape). If it passes, it is stamped with a number, linked to
the entry before it, and filed. You get a receipt. If it fails, you *also*
get a receipt — a refusal, filed in the same ledger with the same care.
Denials are evidence too.

At any point you can ask the clerk for a bundle: the ledger so far, the
things it refers to, the vocabulary, and a signed statement of exactly how
long the ledger is right now. Take that bundle home. Unplug from the
internet. Run a small checking tool on it. It will tell you, line by line,
what it confirmed — every entry links to the last, nothing was removed,
nothing was reordered, the signature matches — and, just as carefully, **what
it did not check.** It never says only "valid." Bring it a bundle from last
week and a bundle from today, and it will prove today's ledger is last
week's ledger with entries added and nothing else.

That is the whole system. Everything else is that same office at larger
scale: policies instead of one rule, organizations endorsing the keys their
people made, agents acting on behalf of the humans who authorized them,
chains from different offices laid side by side to agree on what happened.
The clerk never changes. The clerk is the product.

## Why this matters now

Trust used to have a witness. Someone did the work, and someone could be
held to account. AI removes the witness: agents write, build, buy, and decide
with no one in the room, at a scale no room could hold. Something has to take
the witness's place — and the same machinery that can prove *"I did this,
here is my key"* can be rebuilt to enforce *"you may act only if our key
allows it."* Same technology. Opposite direction. The direction is chosen in
the design.

Recurse chooses the first. The lines that keep it there — and the systems
that will look like Recurse but are the second thing wearing its name — are
in [the Charter](CHARTER.md).

## What it is not

- **Not a logging product.** Logs are written after the fact by whoever runs
  the system. Recurse's record is produced *by the gate*, before the act, and
  no one — including the operator — can rewrite it.
- **Not surveillance.** The record is of *acts under authority*, not of
  people. Your key is yours; contents can be encrypted; policy asks a question
  and never reads your file.
- **Not a blockchain in the speculative sense.** No token, no mining, no
  consensus game. It uses the same well-understood math as git and software
  supply-chain signing — hash chains, Merkle trees, ordinary signatures — and
  nothing more exotic than that.

## Where to go next

- [the Charter](CHARTER.md) — the seven lines that define the name, the systems it refuses,
  and the vow.
- [TECHNICAL-OVERVIEW.md](TECHNICAL-OVERVIEW.md) — what it actually does and how: receipts, the
  ledger, admission, identity, the verifier.
- The four-command heartbeat in the kernel README — run the office yourself
  in five minutes.
