defmodule RecurseVerify.Conformance.AdversarialSignatures do
  @moduledoc """
  Deterministic, test-only hostile-producer bundles. The source is the
  checked-in working golden chain; its publicly documented fixture node
  seed is used only to rebuild that fixture's checkpoint. No deployment
  keys or genesis data are read or changed.

  Each mutation replaces the final request with bytes its recorded actor
  never signed, re-addresses CAS, relinks the final event and re-signs the
  STH. Hash integrity alone therefore cannot discover the false attribution.
  """
  alias RecurseVerify.{Canonical, Chain, DSSE, Merkle}

  def source, do: Path.expand("../cases/golden-a-working-chain/bundle", __DIR__)

  def build(dest, mode)
      when mode in [:empty_signatures, :key_label_substitution, :actor_not_signer] do
    if File.exists?(dest), do: raise(ArgumentError, "destination already exists")
    attacker_private = :crypto.hash(:sha256, "adversarial independent key")
    {attacker_public, _} = :crypto.generate_key(:eddsa, :ed25519, attacker_private)
    attacker_id = DSSE.key_id!("ed25519", attacker_public)

    rewrite_last(source(), dest, fn payload ->
      # Rewriting nonce creates a new request the recorded actor never signed.
      envelope = payload["signed"]

      request =
        envelope["payload"]
        |> Base.decode64!()
        |> Jason.decode!()
        |> Map.put(
          "nonce",
          Base.encode64(:crypto.hash(:sha256, "adversarial-new-request") |> binary_part(0, 16))
        )

      bytes = Canonical.encode(request)
      label = if mode == :key_label_substitution, do: payload["actor"]["id"], else: attacker_id

      sig =
        :crypto.sign(:eddsa, :none, DSSE.pae(envelope["payloadType"], bytes), [
          attacker_private,
          :ed25519
        ])

      signatures =
        if mode == :empty_signatures,
          do: [],
          else: [%{"keyid" => label, "sig" => Base.encode64(sig)}]

      envelope =
        envelope
        |> Map.put("payload", Base.encode64(bytes))
        |> Map.put("signatures", signatures)
        |> Map.put("publicKeys", [
          %{"keyid" => label, "algorithm" => "ed25519", "bytes" => Base.encode64(attacker_public)}
        ])

      payload |> Map.put("nonce", request["nonce"]) |> Map.put("signed", envelope)
    end)
  end

  # Keep the existing curve-profile fixtures reachable after key-id binding:
  # their key labels, actor metadata and projected request now identify the
  # very key whose encoding the fixture tests. The small-order signature
  # works for every message under an unprofiled Ed25519 verifier.
  def curve_profile(dest, mode) when mode in [:small_order, :noncanonical] do
    name =
      if mode == :small_order,
        do: "a-recorded-key-of-small-order",
        else: "a-recorded-key-that-is-not-canonical"

    base = Path.expand("../cases/#{name}/bundle", __DIR__)

    rewrite_last(base, dest, fn payload ->
      envelope = payload["signed"]
      entry = hd(envelope["publicKeys"])
      id = DSSE.key_id!("ed25519", Base.decode64!(entry["bytes"]))
      request = envelope["payload"] |> Base.decode64!() |> Jason.decode!() |> Map.put("actor", id)

      envelope =
        envelope
        |> Map.put("payload", Base.encode64(Canonical.encode(request)))
        |> put_in(["publicKeys", Access.at(0), "keyid"], id)
        |> put_in(["signatures", Access.at(0), "keyid"], id)

      payload
      |> Map.put("signed", envelope)
      |> Map.put("actor", %{"id" => id, "algorithm" => "ed25519", "publicKey" => entry["bytes"]})
    end)
  end

  @doc false
  def rewrite_last(base, dest, mutate) do
    if File.exists?(dest), do: raise(ArgumentError, "destination already exists")
    node_private = :crypto.hash(:sha256, "r5e-golden-key:node")
    File.cp_r!(base, dest)
    {:ok, events} = Chain.read_log(Path.join(dest, "log.jsonl"))
    last = List.last(events)

    relative = fn "sha256:" <> hash ->
      Path.join(["cas", String.slice(hash, 0, 2), String.slice(hash, 2, 62)])
    end

    old_path = Path.join(dest, relative.(last["payload"]))
    payload = old_path |> File.read!() |> Jason.decode!()
    payload = mutate.(payload)
    object_bytes = Canonical.encode(payload)
    address = Canonical.hash_bytes(object_bytes)
    new_path = Path.join(dest, relative.(address))
    File.mkdir_p!(Path.dirname(new_path))
    File.write!(new_path, object_bytes)
    if old_path != new_path, do: File.rm!(old_path)

    last =
      if payload["outcome"] == "denied", do: Map.put(last, "kind", "admission.denied"), else: last

    last = last |> Map.put("payload", address) |> Map.delete("hash")
    last = Map.put(last, "hash", Chain.recompute_hash(last))
    events = List.replace_at(events, -1, last)

    File.write!(
      Path.join(dest, "log.jsonl"),
      Enum.map_join(events, "\n", &Jason.encode!/1) <> "\n"
    )

    manifest_path = Path.join(dest, "manifest.json")
    manifest = manifest_path |> File.read!() |> Jason.decode!()
    leaves = Enum.map(events, & &1["hash"])

    claim =
      manifest["checkpoint"]["checkpoint"]
      |> Map.put("chainHead", last["hash"])
      |> Map.put("merkleRoot", Merkle.hex(Merkle.root(leaves)))

    cp = manifest["checkpoint"]["envelope"]
    cp_bytes = Canonical.encode(claim)

    cp_sig =
      :crypto.sign(:eddsa, :none, DSSE.pae(cp["payloadType"], cp_bytes), [node_private, :ed25519])

    cp =
      cp
      |> Map.put("payload", Base.encode64(cp_bytes))
      |> put_in(["signatures", Access.at(0), "sig"], Base.encode64(cp_sig))

    manifest =
      manifest
      |> put_in(["checkpoint", "checkpoint"], claim)
      |> put_in(["checkpoint", "envelope"], cp)

    File.write!(manifest_path, Jason.encode!(manifest))
    :ok
  end
end
