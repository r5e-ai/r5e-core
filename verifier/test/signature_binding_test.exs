defmodule RecurseVerify.SignatureBindingTest do
  use ExUnit.Case, async: true
  alias RecurseVerify.Conformance.AdversarialSignatures, as: Forgery
  alias RecurseVerify.{Canonical, CAS, DSSE, Identity}

  setup do
    dest =
      Path.join(System.tmp_dir!(), "r5e-signature-test-#{System.unique_integer([:positive])}")

    on_exit(fn -> File.rm_rf!(dest) end)
    {:ok, dest: dest}
  end

  test "the working golden chain has no findings" do
    assert {:ok, report} = RecurseVerify.run(Forgery.source(), posture: "house")
    assert report.findings == []
    assert report.counts.signed == 21
  end

  for {mode, expected} <- [
        empty_signatures: "must carry 1 or 2 signatures",
        key_label_substitution: "does not match its key bytes",
        actor_not_signer: "is not signer 1"
      ] do
    test "a producer cannot hide #{mode} behind a valid checkpoint", %{dest: dest} do
      :ok = Forgery.build(dest, unquote(mode))
      assert {:ok, report} = RecurseVerify.run(dest, posture: "house")
      assert [finding] = report.findings
      assert finding =~ "signature: seq 22"
      assert finding =~ unquote(expected)
      assert report.counts.signed == 20
      assert Enum.any?(report.checked, &String.starts_with?(&1, "checkpoint signature: verified"))
    end
  end

  test "actor must be the first signer, even when the actor also signs" do
    {event, payload} = last_payload()
    envelope = payload["signed"]
    bytes = Base.decode64!(envelope["payload"])
    private = :crypto.hash(:sha256, "independent-first-signer")
    {public, _} = :crypto.generate_key(:eddsa, :ed25519, private)
    id = DSSE.key_id!("ed25519", public)

    signature =
      :crypto.sign(:eddsa, :none, DSSE.pae(envelope["payloadType"], bytes), [private, :ed25519])

    envelope =
      envelope
      |> Map.update!("signatures", &[%{"keyid" => id, "sig" => Base.encode64(signature)} | &1])
      |> Map.update!(
        "publicKeys",
        &[%{"keyid" => id, "algorithm" => "ed25519", "bytes" => Base.encode64(public)} | &1]
      )

    {_line, findings, counts} =
      Identity.check_signatures([{event, %{payload | "signed" => envelope}}])

    assert [finding] = findings
    assert finding =~ "is not signer 1"
    assert counts.signed == 0
  end

  test "ambiguous or missing envelope credentials never count as verified" do
    {event, original} = last_payload()

    mutations = [
      fn p -> update_in(p, ["signed"], &Map.delete(&1, "signatures")) end,
      fn p -> put_in(p, ["signed", "signatures"], nil) end,
      fn p -> update_in(p, ["signed", "publicKeys"], &(&1 ++ &1)) end,
      fn p -> put_in(p, ["signed", "publicKeys"], []) end,
      fn p -> put_in(p, ["signed", "publicKeys", Access.at(0), "algorithm"], %{}) end,
      fn p -> put_in(p, ["signed", "publicKeys", Access.at(0), "bytes"], "AA==") end,
      fn p -> put_in(p, ["signed", "payloadType"], "unrelated-protocol") end,
      fn p -> put_in(p, ["actor", "algorithm"], "unrelated-algorithm") end,
      fn p -> put_in(p, ["actor", "publicKey"], Base.encode64(<<0::256>>)) end,
      fn p -> put_in(p, ["identity"], nil) end,
      fn p -> update_in(p, ["signed"], &Map.put(&1, "extra", true)) end
    ]

    for mutate <- mutations do
      {_line, findings, counts} = Identity.check_signatures([{event, mutate.(original)}])
      assert Enum.any?(findings, &String.starts_with?(&1, "signature:"))
      assert counts.signed == 0
    end
  end

  test "non-object signed requests produce a projection finding" do
    {_event, payload} = last_payload()

    for request <- [nil, [], 7, true, "text"] do
      changed = put_in(payload, ["signed", "payload"], Base.encode64(Canonical.encode(request)))

      assert ["the signed request cannot be decoded, so nothing about it can be projected"] =
               Identity.projection_problems(changed)
    end
  end

  test "small-order fixture still reaches the curve profile after key-id binding" do
    base = Path.expand("../../conformance/cases/a-recorded-key-of-small-order/bundle", __DIR__)
    {:ok, events} = RecurseVerify.Chain.read_log(Path.join(base, "log.jsonl"))
    event = List.last(events)

    payload =
      Path.join([base, "cas", CAS.relative_path(event["payload"])])
      |> File.read!()
      |> Jason.decode!()

    envelope = payload["signed"]
    key = hd(envelope["publicKeys"])
    public = Base.decode64!(key["bytes"])
    sig = hd(envelope["signatures"]) |> Map.fetch!("sig") |> Base.decode64!()
    assert key["keyid"] == DSSE.key_id!("ed25519", public)
    assert key["keyid"] == payload["actor"]["id"]
    refute DSSE.ed25519_admissible?(sig, public)
    {:ok, report} = RecurseVerify.run(base)
    assert [finding] = report.findings
    assert finding =~ "does not verify over the recorded payload"
  end

  defp last_payload do
    {:ok, events} = RecurseVerify.Chain.read_log(Path.join(Forgery.source(), "log.jsonl"))
    event = List.last(events)

    payload =
      Path.join([Forgery.source(), "cas", CAS.relative_path(event["payload"])])
      |> File.read!()
      |> Jason.decode!()

    {event, payload}
  end
end
