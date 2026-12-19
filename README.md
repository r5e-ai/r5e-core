> [!WARNING]
> **Archived — Superseded by the current Provenance v2 repositories.**
> This repository preserves an earlier pre-Provenance-v2 release for historical reference and is no longer maintained.
>
> For the current open-source r5e protocol, governance gateway, and offline verifiers, see:
> - **[r5e-ai/r5e-spec](https://github.com/r5e-ai/r5e-spec)** — Core v1 / Provenance v2 kind definitions, wire schemas, and conformance vectors
> - **[r5e-ai/r5e-gateway](https://github.com/r5e-ai/r5e-gateway)** — Governance gateway (inline Cedar policy enforcement, Provenance v2 chain, admin console, and Explorer)
> - **[r5e-ai/r5e-endpoint-helper](https://github.com/r5e-ai/r5e-endpoint-helper)** — Local MCP/subprocess Cedar policy gate and endpoint supervisor
> - **[r5e-ai/r5e-verify-rs](https://github.com/r5e-ai/r5e-verify-rs)** — Clean-room offline Rust and zero-import WebAssembly verifier
> - **[r5e-ai/r5e-verify-py](https://github.com/r5e-ai/r5e-verify-py)** — Clean-room offline Python verifier
> - **[explorer.r5e.io](https://explorer.r5e.io)** — Public chain explorer (alpha)

---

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

## Steward keys

Releases of this repository are signed by the steward, r5e Inc., with keys held on hardware.

- **Root key** (signs the release freight, and later governance acts on the public chain): `key:ed25519:sha256:aeb2f4f7d81d87ce8e9f437fa5bada43d41d7cf5badcceffdf37403ddfee53fc`
- **Release signing key** (signs tags; a device key, not the root): `sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIBtRc8IONTDUOq5HioZEa1qpH9XT4z80VM0tcdJ8lSImAAAAD3NzaDpyNWUtcmVsZWFzZQ== Thomas Jones (gitlab.com)`

To check a tag: put the line `thomas@runr5e.ai namespaces="git" sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIBtRc8IONTDUOq5HioZEa1qpH9XT4z80VM0tcdJ8lSImAAAAD3NzaDpyNWUtcmVsZWFzZQ== Thomas Jones (gitlab.com)` in a file, then `git -c gpg.format=ssh -c gpg.ssh.allowedSignersFile=<that file> tag -v v1.0.0`. To check a release's freight: download `freight.dsse.json` and `verify-freight.py` from the release and run `python3 verify-freight.py freight.dsse.json key:ed25519:sha256:aeb2f4f7d81d87ce8e9f437fa5bada43d41d7cf5badcceffdf37403ddfee53fc` (needs the `cryptography` package). The freight for v1.0.0 is `bytes:sha256:7c9d09d5128ba090ff339455db150091fd6fd7b2dbf1ce1e9e2297831ae288fd`.
