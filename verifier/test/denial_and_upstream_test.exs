defmodule RecurseVerify.DenialAndUpstreamTest do
  use ExUnit.Case, async: true
  alias RecurseVerify.Conformance.DenialAndUpstream, as: Fixtures

  for {_name, mode} <- RecurseVerify.Conformance.DenialAndUpstream.cases() do
    test "evidence probe #{mode}" do
      dest =
        Path.join(
          System.tmp_dir!(),
          "r5e-composed-evidence-#{System.unique_integer([:positive])}"
        )

      try do
        Fixtures.build(dest, unquote(mode))
        assert {:ok, report} = RecurseVerify.run(dest)

        case unquote(mode) do
          :denied_signature ->
            assert Enum.any?(report.findings, &(&1 =~ "signature: seq 10"))
            assert report.counts.denied_signed == 0

          :denied_nonce ->
            assert Enum.any?(report.findings, &(&1 =~ "projection: seq 10" and &1 =~ "nonce"))
            assert report.counts.denied_signed == 1
            assert report.counts.denied_projected == 0

          mode when mode in [:denied_actor, :denied_spec, :denied_null_spec] ->
            assert report.findings == []
            assert report.counts.denied_signed == 1
            assert report.counts.denied_projected == 1
            assert Enum.any?(report.not_checked, &(&1 =~ "denied input at seq 10"))

          :upstream_ok ->
            assert report.findings == []
            assert Enum.any?(report.checked, &String.starts_with?(&1, "upstream policy[1]:"))

          :upstream_missing ->
            assert Enum.any?(report.findings, &(&1 =~ "evaluation record" and &1 =~ "missing"))

          :upstream_mismatch ->
            assert Enum.any?(report.findings, &(&1 =~ "evaluation record" and &1 =~ "matched"))

          :upstream_malformed ->
            assert Enum.any?(report.findings, &(&1 =~ "policy record that is not an object"))

          :checkpoint_signature ->
            assert Enum.any?(report.findings, &(&1 =~ "invalid_signature_base64"))
        end
      after
        File.rm_rf!(dest)
      end
    end
  end

  test "rejected route binding is disclosed without trusting the reason string" do
    source = RecurseVerify.Conformance.AdversarialSignatures.source()
    {:ok, events} = RecurseVerify.Chain.read_log(Path.join(source, "log.jsonl"))
    event = List.last(events)

    payload =
      Path.join([source, "cas", RecurseVerify.CAS.relative_path(event["payload"])])
      |> File.read!()
      |> Jason.decode!()

    payload =
      payload
      |> Map.put("outcome", "denied")
      |> Map.put("reason", "untrusted arbitrary reason")
      |> put_in(["target", "group"], "different.example")

    {_lines, findings, disclosures, counts} =
      RecurseVerify.Identity.check_denials([{event, payload}])

    assert findings == []
    assert counts.denied_signed == 1
    assert counts.denied_projected == 1
    assert Enum.any?(disclosures, &(&1 =~ "signed target's group"))
  end

  test "dropping a denial identity discloses missing checks instead of failed signatures" do
    source =
      Path.join(System.tmp_dir!(), "r5e-unsigned-denial-#{System.unique_integer([:positive])}")

    dest = source <> "-unsigned"

    try do
      Fixtures.build(source, :denied_signature)
      assert {:ok, signed_report} = RecurseVerify.run(source)
      assert Enum.any?(signed_report.findings, &(&1 =~ "signature: seq 10"))
      assert signed_report.counts.denied_unsigned == 0

      RecurseVerify.Conformance.AdversarialSignatures.rewrite_last(source, dest, fn payload ->
        # Even leaving a forged envelope beside the record cannot turn omission
        # into successful verification or establish that it is genuinely old.
        Map.delete(payload, "identity")
      end)

      assert {:ok, report} = RecurseVerify.run(dest)
      assert report.findings == []
      assert report.counts.denials == 1
      assert report.counts.denied_unsigned == 1
      assert report.counts.denied_signed == 0
      assert report.counts.denied_projected == 0

      assert Enum.any?(
               report.checked,
               &(&1 ==
                   "denial signatures: 0 of 0 recorded denials signed and verified with the keys on their payloads; 0 of 0 copied request projections match; 1 legacy unsigned denials")
             )

      assert Enum.any?(
               report.not_checked,
               &(&1 =~ "1 recorded denials have no identity member" and
                   &1 =~ "were not checked" and &1 =~ "predate signatures or omitted them")
             )

      {:ok, events} = RecurseVerify.Chain.read_log(Path.join(dest, "log.jsonl"))
      event = List.last(events)

      explicit_null =
        Path.join([dest, "cas", RecurseVerify.CAS.relative_path(event["payload"])])
        |> File.read!()
        |> Jason.decode!()
        |> Map.put("identity", nil)

      {_lines, findings, _disclosures, counts} =
        RecurseVerify.Identity.check_denials([{event, explicit_null}])

      assert counts.denied_unsigned == 0
      assert Enum.any?(findings, &(&1 =~ "the recorded identity is not signed"))
    after
      File.rm_rf!(source)
      File.rm_rf!(dest)
    end
  end

  test "each nested upstream layer receives its own evidence check" do
    source =
      Path.join(System.tmp_dir!(), "r5e-upstream-source-#{System.unique_integer([:positive])}")

    dest = source <> "-nested"

    try do
      Fixtures.build(source, :upstream_ok)

      RecurseVerify.Conformance.AdversarialSignatures.rewrite_last(source, dest, fn payload ->
        upstream = payload["policy"]["upstreamPolicy"]
        child = Map.put(upstream, "matched", ["forged-at-second-layer"])
        put_in(payload, ["policy", "upstreamPolicy", "upstreamPolicy"], child)
      end)

      {:ok, report} = RecurseVerify.run(dest)
      assert Enum.any?(report.checked, &String.starts_with?(&1, "upstream policy[2]:"))
      assert Enum.any?(report.findings, &(&1 =~ "matched" and &1 =~ "forged-at-second-layer"))
    after
      File.rm_rf!(source)
      File.rm_rf!(dest)
    end
  end
end
