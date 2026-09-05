defmodule RecurseVerify.Spec07R2Test do
  @moduledoc """
  One group per ruling of the spec/07 r2 adjudication (2026-09-05): the
  eight questions the clean-room verifiers asked, each answered in the
  spec and pinned here before the kit pins the bytes.
  """
  use ExUnit.Case, async: true

  alias RecurseVerify.Conformance.AdversarialSignatures, as: Forgery
  alias RecurseVerify.{Authority, Bundle, CAS, Chain, CLI, Value}

  @bootstrap Path.expand("../../conformance/cases/golden-a-fresh-bootstrap-chain/bundle", __DIR__)
  @derived Path.expand("../../conformance/cases/derived-object-resolves/bundle", __DIR__)
  @ts "2026-06-01T00:00:00Z"

  setup do
    dest = Path.join(System.tmp_dir!(), "r5e-spec07-r2-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf!(dest) end)
    {:ok, dest: dest}
  end

  describe "ruling 1 (§1.1): the placeholder is the longest valid-UTF-8 prefix of the first 80 bytes" do
    test "bytes that were never UTF-8 end the prefix" do
      assert [%{"seq" => nil, "malformed" => "A"}] = Chain.decode_log(<<0x41, 0xFF, 0x42, 0x0A>>)
    end

    test "a cut inside a multibyte character drops the partial character" do
      head = String.duplicate("x", 79)
      assert [%{"malformed" => ^head}] = Chain.decode_log(head <> "é\n")
    end

    test "exactly 80 valid bytes are taken whole, and the 81st is not" do
      line = String.duplicate("y", 80)
      assert [%{"malformed" => ^line}] = Chain.decode_log(line <> "\n")
      assert [%{"malformed" => ^line}] = Chain.decode_log(line <> "z\n")
    end
  end

  describe "ruling 2 (§1.1, §10.6): nesting deeper than 512 is a parse failure" do
    test "the bound is 512 and the event object is depth 1" do
      assert Chain.max_depth() == 512
      at = nested(511)
      past = nested(512)
      assert Chain.within_depth?(at)
      refute Chain.within_depth?(past)
      assert [%{"seq" => 1}] = Chain.decode_log(at <> "\n")
      assert [%{"seq" => nil, "malformed" => malformed}] = Chain.decode_log(past <> "\n")
      assert malformed == binary_part(past, 0, 80)
    end

    test "brackets inside strings open nothing, escapes included" do
      line = ~s({"seq":1,"s":") <> String.duplicate("[", 600) <> ~s("})
      assert Chain.within_depth?(line)
      assert [%{"seq" => 1}] = Chain.decode_log(line <> "\n")
      escaped = ~s({"seq":1,"s":"\\"[","t":"\\\\"})
      assert Chain.within_depth?(escaped)
      assert [%{"seq" => 1, "s" => "\"[", "t" => "\\"}] = Chain.decode_log(escaped <> "\n")
    end
  end

  describe "ruling 3 (§1, §9.4): a bundle member that is a symbolic link is absent" do
    test "a linked log is not a bundle", %{dest: dest} do
      File.mkdir_p!(dest)
      File.ln_s!(Path.join(@bootstrap, "log.jsonl"), Path.join(dest, "log.jsonl"))
      assert Bundle.read(dest, ["log.jsonl"]) == :absent
      assert {:error, "no log.jsonl in " <> _} = RecurseVerify.run(dest)
    end

    test "a linked manifest is no manifest", %{dest: dest} do
      File.cp_r!(@bootstrap, dest)
      File.rm!(Path.join(dest, "manifest.json"))
      File.ln_s!(Path.join(@bootstrap, "manifest.json"), Path.join(dest, "manifest.json"))
      assert {:ok, report} = RecurseVerify.run(dest)
      assert Enum.any?(report.findings, &String.starts_with?(&1, "no readable manifest.json"))
    end

    test "a linked CAS object is a gap, even when its target is the right bytes", %{dest: dest} do
      File.cp_r!(@bootstrap, dest)
      {:ok, [first | _]} = Chain.read_log(Path.join(dest, "log.jsonl"))
      relative = CAS.relative_path(first["payload"])
      object = Path.join([dest, "cas", relative])
      File.rm!(object)
      File.ln_s!(Path.join([@bootstrap, "cas", relative]), object)
      assert CAS.get(Path.join(dest, "cas"), first["payload"]) == {:error, :not_found}
      assert {:ok, report} = RecurseVerify.run(dest)
      assert Enum.any?(report.findings, &(&1 =~ "gap: payload " and &1 =~ " for event seq 1 "))
    end

    test "a linked directory on the way makes everything below it absent", %{dest: dest} do
      File.mkdir_p!(dest)
      File.ln_s!(Path.join(@bootstrap, "kinds"), Path.join(dest, "kinds"))
      assert Bundle.list(dest, ["kinds"], :regular) == []
      assert Bundle.read(dest, ["kinds", "core.r5e.io_v1_Badge.json"]) == :absent
    end
  end

  describe "ruling 4 (§9.1): a singleton option given twice is a usage error" do
    test "--prior, --posture and --trust-file each take one value, once" do
      assert CLI.parse(["b", "--posture", "house", "--posture", "commons"]) == :usage
      assert CLI.parse(["b", "--prior", "x", "--prior", "y"]) == :usage
      assert CLI.parse(["b", "--trust-file", "x", "--trust-file", "y"]) == :usage
    end

    test "--trust may repeat and the singletons may appear once" do
      assert {:ok, "b", opts} =
               CLI.parse(["b", "--posture", "house", "--trust", "k1", "--trust", "k2=l"])

      assert opts[:posture] == "house"
      assert opts[:trust] == ["k1", "k2=l"]
      assert opts[:prior] == nil
      assert opts[:trust_file] == nil
    end
  end

  describe "ruling 5 (§2.6, §§4.3, 4.6.2, 4.9, 7.3): comparisons on seq are between integers only" do
    test "a non-integer seq is never earlier, later, greatest or earliest" do
      refute Value.seq_lt?("2", 3)
      refute Value.seq_lt?(2, "3")
      refute Value.seq_gt?("4", 3)
      refute Value.seq_ge?("3", 3)
      refute Value.seq_lt?(nil, 3)
      assert Value.seq_lt?(2, 3)
      assert Value.seq_ge?(3, 3)

      # display order: integers ascending, then the rest in chain order
      assert Enum.sort_by([{"2", 0}, {5, 1}, {nil, 2}, {1, 3}], fn {s, i} ->
               Value.seq_order(s, i)
             end) ==
               [{1, 3}, {5, 1}, {"2", 0}, {nil, 2}]
    end

    test "an authority event whose seq is a string is not an authority event for the act citing it" do
      index = Authority.build([endorsement("h2", "2"), endorsement("h9", 9)])

      assert %{ok: false, reason: "not an authority event"} =
               Authority.effective(index, "event:h2", 3, @ts)

      assert %{ok: true} = Authority.effective(index, "event:h9", 10, @ts)
    end

    test "an edge whose seq is a string is never live" do
      index = Authority.build([succession("s1", "1", "A", "C"), succession("s2", 2, "A", "D")])
      assert Enum.map(Authority.edges_at(index, 10), & &1.successor) == ["D"]
    end
  end

  describe "ruling 6 (§4.6.2): the walk follows the unique live edge only" do
    test "two live edges into one key stop the walk at that key" do
      one = Authority.build([succession("s1", 1, "A", "C")])
      assert Authority.ancestors(one, "C", 10) == ["A"]
      assert Authority.matches(one, "A", "C", 10)

      two = Authority.build([succession("s1", 1, "A", "C"), succession("s2", 2, "B", "C")])
      assert Authority.ancestors(two, "C", 10) == []
      refute Authority.matches(two, "A", "C", 10)
      # before the second edge was on the chain the relation was unambiguous
      assert Authority.ancestors(two, "C", 2) == ["A"]
    end

    test "two live edges out of one key stop the walk down" do
      two = Authority.build([succession("s1", 1, "A", "B"), succession("s2", 2, "A", "C")])
      assert Authority.head(two, "A", 10) == "A"
      assert Authority.head(two, "A", 2) == "B"
    end
  end

  describe "ruling 7 (§§4.5, 4.6, 8): set members that are not strings sort and print as q(v)" do
    test "the member key" do
      assert Value.member("k") == "k"
      assert Value.member(%{}) == "%{}"
      assert Value.member(%{"b" => 1, "a" => [nil]}) == ~s(%{"a" => [nil], "b" => 1})
      # "%" (0x25) sorts before "7" (0x37) and before every letter
      assert Enum.sort_by([%{}, "z", 7, "a"], &Value.member/1) == [%{}, 7, "a", "z"]
    end

    test "an actor.id that is an object is one actor, printed as %{}", %{dest: dest} do
      :ok = Forgery.rewrite_last(@bootstrap, dest, &put_in(&1, ["actor", "id"], %{}))
      assert {:ok, report} = RecurseVerify.run(dest)

      assert Enum.any?(
               report.checked,
               &String.contains?(
                 &1,
                 "by 2 actor(s) (key:ed25519:sha256:d8d398264bc12521062c4b88d20d16ce868f22ab6ddd875aeb88ce2dcf4979cf, %{})"
               )
             )
    end
  end

  describe "ruling 8 (§4.9): casObjectEvent absent means absent or null" do
    test "a derived object whose manifest entry records casObjectEvent null is reconciled" do
      {:ok, events} = Chain.read_log(Path.join(@derived, "log.jsonl"))

      entries =
        for event <- events,
            {:ok, bytes} <- [CAS.get(Path.join(@derived, "cas"), event["payload"])],
            entry <- List.wrap(Jason.decode!(bytes)["resolvedRefs"]),
            entry["class"] == "bytes",
            do: entry

      assert [%{"casObjectEvent" => nil}] = entries

      assert {:ok, report} = RecurseVerify.run(@derived)
      refute Enum.any?(report.findings, &String.starts_with?(&1, "refs:"))
    end
  end

  # -- synthetic chains for the authority index -------------------------

  defp nested(arrays) do
    ~s({"seq":1,"x":) <> String.duplicate("[", arrays) <> String.duplicate("]", arrays) <> "}"
  end

  defp endorsement(hash, seq) do
    {%{"seq" => seq, "hash" => hash, "ts" => @ts},
     %{
       "outcome" => "admitted",
       "actor" => %{"id" => "root"},
       "target" => %{"group" => "core.r5e.io", "version" => "v1", "kind" => "Endorsement"},
       "spec" => %{
         "subject" => "S",
         "kinds" => ["*"],
         "mayIssue" => true,
         "notBefore" => "2026-01-01T00:00:00Z",
         "notAfter" => "2036-01-01T00:00:00Z"
       }
     }}
  end

  defp succession(hash, seq, predecessor, successor) do
    {%{"seq" => seq, "hash" => hash, "ts" => @ts},
     %{
       "outcome" => "admitted",
       "actor" => %{"id" => predecessor},
       "target" => %{"group" => "core.r5e.io", "version" => "v1", "kind" => "Succession"},
       "spec" => %{"predecessor" => predecessor, "successor" => successor}
     }}
  end
end
