defmodule RecurseVerify.Conformance.DenialAndUpstream do
  alias RecurseVerify.{Canonical, CAS, Chain, DSSE}
  alias RecurseVerify.Conformance.AdversarialSignatures, as: Builder

  def cases do
    [
      {"a-denial-with-a-forged-signature", :denied_signature},
      {"a-denial-with-a-rewritten-copied-nonce", :denied_nonce},
      {"a-denial-recording-a-claimed-actor-mismatch", :denied_actor},
      {"a-denial-recording-a-submitted-spec-mismatch", :denied_spec},
      {"a-denial-recording-an-unencodable-spec", :denied_null_spec},
      {"an-upstream-policy-with-consistent-evidence", :upstream_ok},
      {"an-upstream-policy-with-missing-evaluation", :upstream_missing},
      {"an-upstream-policy-with-mismatched-evaluation", :upstream_mismatch},
      {"a-malformed-upstream-policy", :upstream_malformed},
      {"a-checkpoint-with-a-nonobject-signature", :checkpoint_signature}
    ]
  end

  def wrapper_cases do
    [
      {"an-unevaluated-wrapper-with-upstream-denial", :wrapper_valid},
      {"nested-unevaluated-wrappers-with-upstream-denial", :wrapper_nested},
      {"an-unevaluated-wrapper-with-malformed-upstream", :wrapper_malformed},
      {"an-unevaluated-wrapper-with-missing-evaluation", :wrapper_missing},
      {"an-unevaluated-wrapper-with-mismatched-evaluation", :wrapper_mismatch},
      {"an-unevaluated-wrapper-with-upstream-allow", :wrapper_allow}
    ]
  end

  def wrapper_reason(:wrapper_valid),
    do:
      "The explicit unevaluated refusal wrapper has matching upstream denial evidence. The report adds the evidence-backed wrapper clause and records no blind-denial finding."

  def wrapper_reason(:wrapper_nested),
    do:
      "The nested explicit refusal wrappers lead to matching upstream denial evidence. The report adds the wrapper clause at each unevaluated layer and checks the terminal evaluation separately."

  def wrapper_reason(:wrapper_malformed),
    do:
      "The upstream block is not an object. The expected report retains the outer blind-denial finding and identifies the malformed upstream record."

  def wrapper_reason(:wrapper_missing),
    do:
      "The upstream denial cites an evaluation record absent from the bundle. The expected report retains the outer blind-denial finding and the missing-evaluation finding."

  def wrapper_reason(:wrapper_mismatch),
    do:
      "The upstream denial's matched policies disagree with its evaluation record. The expected report retains the outer blind-denial finding and identifies the evidence mismatch."

  def wrapper_reason(:wrapper_allow),
    do:
      "The outer refusal wraps a recorded upstream allowance. The expected report retains the blind-denial finding because allowing evidence cannot explain a denial."

  def build(dest, mode)
      when mode in [
             :denied_signature,
             :denied_nonce,
             :denied_actor,
             :denied_spec,
             :denied_null_spec
           ] do
    source = Path.expand("../cases/golden-a-fresh-bootstrap-chain/bundle", __DIR__)

    Builder.rewrite_last(source, dest, fn payload ->
      payload =
        payload
        |> Map.put("outcome", "denied")
        |> Map.put("reason", "authorize: fixture rejection")

      # These are producer-built evidence probes, not executions of the kernel.
      # Drop the policy claim: early input refusals never reach policy.
      payload = Map.delete(payload, "policy")

      case mode do
        :denied_signature ->
          update_in(payload, ["signed", "signatures", Access.at(0), "sig"], fn encoded ->
            <<first, rest::binary>> = Base.decode64!(encoded)
            Base.encode64(<<Bitwise.bxor(first, 1), rest::binary>>)
          end)

        :denied_nonce ->
          Map.put(payload, "nonce", "producer-substitution")

        :denied_actor ->
          envelope = payload["signed"]
          request = envelope["payload"] |> Base.decode64!() |> Jason.decode!()
          claimed = DSSE.key_id!("ed25519", <<1::256>>)
          request = Map.put(request, "actor", claimed)
          bytes = Canonical.encode(request)

          signature =
            :crypto.sign(:eddsa, :none, DSSE.pae(envelope["payloadType"], bytes), [
              :crypto.hash(:sha256, "r5e-golden-key:node"),
              :ed25519
            ])

          envelope =
            envelope
            |> Map.put("payload", Base.encode64(bytes))
            |> put_in(["signatures", Access.at(0), "sig"], Base.encode64(signature))

          payload
          |> Map.put("signed", envelope)
          |> Map.put("reason", "authenticate: actor mismatch: fixture claimed another key")

        :denied_spec ->
          payload
          |> put_in(["spec", "role"], "substituted-sidecar")
          |> Map.put("reason", "validateStructure: spec address mismatch: fixture sidecar")

        :denied_null_spec ->
          payload
          |> Map.put("spec", nil)
          |> Map.put("reason", "validateStructure: floats are not admissible")
      end
    end)

    # Mirror the event kind; it is also covered by the rebuilt chain/STH.
    # The verifier reads outcome from the payload, not this redundant field.
    :ok
  end

  def build(dest, :checkpoint_signature) do
    File.cp_r!(Path.expand("../cases/golden-a-fresh-bootstrap-chain/bundle", __DIR__), dest)
    update_manifest(dest, &put_in(&1, ["checkpoint", "envelope", "signatures"], [7]))
  end

  def build(dest, mode)
      when mode in [
             :upstream_ok,
             :upstream_missing,
             :upstream_mismatch,
             :upstream_malformed,
             :wrapper_valid,
             :wrapper_nested,
             :wrapper_malformed,
             :wrapper_missing,
             :wrapper_mismatch,
             :wrapper_allow
           ] do
    source = Path.expand("../cases/golden-a-fresh-bootstrap-chain/bundle", __DIR__)
    wrapper? = mode in Enum.map(wrapper_cases(), &elem(&1, 1))
    decision = if wrapper? and mode != :wrapper_allow, do: "deny", else: "allow"

    source_bytes =
      if decision == "deny",
        do: "forbid(principal, action, resource);",
        else: "permit(principal, action, resource);"

    build_bytes =
      Canonical.encode(%{
        "format" => "r5e.engine-build/1",
        "engine" => "fixture",
        "note" => "synthetic evidence for consistency checks; no policy engine was run"
      })

    source_addr = "bytes:" <> Canonical.hash_bytes(source_bytes)
    build_addr = "bytes:" <> Canonical.hash_bytes(build_bytes)
    {:ok, events} = Chain.read_log(Path.join(source, "log.jsonl"))
    first = hd(events)

    kind_payload =
      Path.join([source, "cas", CAS.relative_path(first["payload"])])
      |> File.read!()
      |> Jason.decode!()

    kind_address = Canonical.address(kind_payload["spec"])

    record = %{
      "format" => "r5e.policy-evaluation/1",
      "engine" => "fixture",
      "engineBuild" => build_addr,
      "kindDefinition" => kind_address,
      "bundle" => kind_address,
      "source" => source_addr,
      "shape" => nil,
      "decision" => decision,
      "matched" => [],
      "requestBytes" => Base.encode64("{}"),
      "entitiesBytes" => Base.encode64("[]"),
      "resolution" => [],
      "resolvedAuthority" => []
    }

    record_bytes = Canonical.encode(record)
    evaluation = "bytes:" <> Canonical.hash_bytes(record_bytes)
    addresses = [source_addr, build_addr, evaluation]

    upstream =
      record
      |> Map.take(~w(engine engineBuild bundle source shape decision matched))
      |> Map.put("evaluation", evaluation)

    upstream =
      if mode in [:upstream_mismatch, :wrapper_mismatch],
        do: Map.put(upstream, "matched", ["invented-policy"]),
        else: upstream

    upstream =
      if mode in [:upstream_malformed, :wrapper_malformed], do: "not-an-object", else: upstream

    Builder.rewrite_last(source, dest, fn payload ->
      payload =
        if wrapper? do
          wrapper = refusal_wrapper(upstream)
          wrapper = if mode == :wrapper_nested, do: refusal_wrapper(wrapper), else: wrapper

          payload
          |> Map.put("policy", wrapper)
          |> Map.put("outcome", "denied")
          |> Map.put("reason", "authorize: upstream refused; not evaluated here")
        else
          put_in(payload, ["policy", "upstreamPolicy"], upstream)
        end

      Map.put(payload, "derivedObjects", addresses)
    end)

    for {address, bytes} <- [
          {source_addr, source_bytes},
          {build_addr, build_bytes},
          {evaluation, record_bytes},
          {kind_address, Canonical.encode(kind_payload["spec"])}
        ],
        not (mode in [:upstream_missing, :wrapper_missing] and address == evaluation) do
      path = Path.join([dest, "cas", CAS.relative_path(address)])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, bytes)
    end

    update_manifest(
      dest,
      &Map.update(&1, "derivedObjects", addresses, fn existing ->
        Enum.uniq(existing ++ addresses)
      end)
    )
  end

  defp refusal_wrapper(upstream) do
    %{
      "engine" => "fixture-wrapper",
      "decision" => "deny",
      "bundle" => nil,
      "evaluation" => nil,
      "evaluated" => false,
      "reason" => "upstreamRefused",
      "matched" => [],
      "upstreamPolicy" => upstream
    }
  end

  defp update_manifest(dest, fun) do
    path = Path.join(dest, "manifest.json")
    data = path |> File.read!() |> Jason.decode!() |> fun.()
    File.write!(path, Jason.encode!(data))
  end
end
