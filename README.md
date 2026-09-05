# r5e-core

The r5e protocol, its charter, the offline reference verifier, and the
verifier conformance kit. A verifier reads an exported bundle and reports
its checks, findings, and limits without contacting the producing service.

## Verify the included genesis bundle

Requires Elixir 1.19 or later within the 1.x series and Erlang/OTP with crypto
support. From this repository's root:

```sh
cd verifier
mix deps.get
mix escript.build
./recurse_verify ../genesis/bundle
```

Read the complete report. Its [output doctrine](spec/07-verifier.md#7-the-not-checked-block)
defines how its limits travel with quoted output. The original
[genesis verification record](genesis/genesis-verification.real.txt) is
preserved; [the artifact note](docs/genesis-verification-record.md) explains
why today's report differs.

## Pages

| Page | For |
|---|---|
| [Verifier](verifier/README.md) | verify another bundle, supply an earlier checkpoint or reader trust pins |
| [Conformance](conformance/README.md) | compare another verifier with the reference |
| [Protocol](spec/00-kernel.md) | implement the protocol and find its normative contracts |
| [Charter](CHARTER.md) | read the governing commitments and the [signing statement](SIGNING-STATEMENT.md) |
| [Governance](GOVERNANCE.md) | understand document authority and amendment rules |
| [Project introduction](RECURSE.md) | understand the project and its vocabulary |
| [Technical overview](TECHNICAL-OVERVIEW.md) | distinguish implementation from design |

Identity in this revision names the actor of record by key; the self, a
first-class holder of keys, is the next revision and is stated as a
direction in [spec/06](spec/06-identity.md#identity-in-this-revision). A
deployment adding its own person type should treat it as an endorsement of
a self, not as the self.

The reference server is in the sibling [r5e-kernel](../r5e-kernel/README.md)
repository. Clone it beside this repository when developing the kernel;
its verifier dependency points here.

## Release candidate — 2026-09-05

The included genesis bundle records the charter admission on 2026-09-01.
The verifier kit contains:

| Cases | Location |
|---:|---|
| 104 | `conformance/cases/` |

[Conformance](conformance/README.md) gives the validation command and states
what agreement on this kit establishes.

## License

Copyright (c) 2026 r5e Inc. Licensed `Apache-2.0` ([LICENSE](LICENSE), scope in
[LICENSE.md](LICENSE.md)), covering the protocol, charter, verifier and
conformance kit.

Contributions take the Developer Certificate of Origin and no contributor
agreement, now or later: [CONTRIBUTING.md](CONTRIBUTING.md).
[Security](SECURITY.md) · [Code of conduct](CODE_OF_CONDUCT.md)
