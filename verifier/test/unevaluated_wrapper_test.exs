# SPDX-License-Identifier: Apache-2.0
defmodule RecurseVerify.UnevaluatedWrapperTest do
  use ExUnit.Case, async: true
  alias RecurseVerify.{Canonical, CAS}
  alias RecurseVerify.Conformance.{AdversarialSignatures, DenialAndUpstream}

  for mode <- [
        :valid,
        :nested,
        :no_marker,
        :unmarked_outer_with_valid_inner,
        :missing_upstream,
        :malformed,
        :allow,
        :error,
        :missing_record,
        :mismatch,
        :missing_bundle,
        :tampered_record,
        :fake_execution
      ] do
    @tag wrapper_mode: mode
    test "unevaluated refusal wrapper: #{mode}", %{wrapper_mode: mode} do
      root = Path.join(System.tmp_dir!(), "wrapper-#{System.unique_integer([:positive])}")
      File.mkdir_p!(root)
      on_exit(fn -> File.rm_rf(root) end)
      source = Path.join(root, "source")
      dest = Path.join(root, "bundle")
      DenialAndUpstream.build(source, :upstream_ok)

      AdversarialSignatures.rewrite_last(source, dest, fn payload ->
        upstream = payload["policy"]["upstreamPolicy"]
        previous = upstream["evaluation"]
        {:ok, bytes} = CAS.get(Path.join(source, "cas"), previous)
        record = bytes |> Jason.decode!() |> Map.put("decision", "deny")

        record =
          if mode in [:allow, :error],
            do: Map.put(record, "decision", to_string(mode)),
            else: record

        bytes = Canonical.encode(record)
        address = "bytes:" <> Canonical.hash_bytes(bytes)

        upstream =
          upstream |> Map.put("decision", record["decision"]) |> Map.put("evaluation", address)

        upstream =
          if mode == :mismatch, do: Map.put(upstream, "matched", ["fabricated"]), else: upstream

        upstream =
          if mode == :missing_bundle, do: Map.put(upstream, "bundle", nil), else: upstream

        wrapper = wrap(upstream)
        wrapper = if mode == :nested, do: wrap(wrapper), else: wrapper

        wrapper =
          if mode == :unmarked_outer_with_valid_inner,
            do: wrap(wrapper) |> Map.delete("evaluated"),
            else: wrapper

        wrapper = if mode == :no_marker, do: Map.delete(wrapper, "evaluated"), else: wrapper

        wrapper =
          if mode == :missing_upstream, do: Map.delete(wrapper, "upstreamPolicy"), else: wrapper

        wrapper =
          if mode == :malformed, do: Map.put(wrapper, "upstreamPolicy", "bad"), else: wrapper

        wrapper =
          if mode == :fake_execution, do: Map.put(wrapper, "evaluation", address), else: wrapper

        # Producer-built consistency probe: no engine is claimed to have run
        # during fixture construction. The upstream record is explicit fixture evidence.
        Process.put(:wrapper_record, {address, bytes, previous})

        payload
        |> Map.put("policy", wrapper)
        |> Map.put("derivedObjects", [address | List.delete(payload["derivedObjects"], previous)])
      end)

      {address, bytes, previous} = Process.delete(:wrapper_record)
      File.rm!(Path.join([dest, "cas", CAS.relative_path(previous)]))
      path = Path.join([dest, "cas", CAS.relative_path(address)])
      File.mkdir_p!(Path.dirname(path))

      unless mode == :missing_record do
        File.write!(path, if(mode == :tampered_record, do: bytes <> " ", else: bytes))
      end

      manifest_path = Path.join(dest, "manifest.json")
      manifest = manifest_path |> File.read!() |> Jason.decode!()

      manifest =
        Map.update!(manifest, "derivedObjects", fn refs ->
          [address | List.delete(refs, previous)]
        end)

      File.write!(manifest_path, Jason.encode!(manifest))

      assert {:ok, report} = RecurseVerify.run(dest)

      if mode in [:valid, :nested] do
        assert report.findings == [], Enum.join(report.findings, "\n")

        assert Enum.any?(
                 report.checked,
                 &(&1 =~
                     "unevaluated refusal wrappers backed by consistent upstream denial evidence")
               )
      else
        assert Enum.any?(report.findings, &(&1 =~ "with no policy object in force")),
               inspect(report.findings)
      end
    end
  end

  defp wrap(upstream) do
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
end
