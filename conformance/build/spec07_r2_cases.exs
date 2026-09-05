# From verifier/: mix run ../conformance/build/spec07_r2_cases.exs
#
# Builds the thirteen fixtures spec/07 r2 added (the adjudication of
# 2026-09-05: invalid UTF-8, the nesting bound, symbolic links, a repeated
# singleton flag, a string `seq`, two live successions into one key, and
# non-string set members). Existing fixtures must be byte-identical, links
# included; nothing here records an expected report. Bundles that need a
# real chain are rebuilt from checked-in cases with the publicly
# documented golden node seed, never from genesis or deployment keys.
defmodule RecurseVerify.Conformance.Spec07R2 do
  alias RecurseVerify.{Canonical, CAS, Chain, DSSE, Merkle}

  @cases Path.expand("../cases", __DIR__)
  @node_private :crypto.hash(:sha256, "r5e-golden-key:node")
  @middle_endorser "key:ed25519:sha256:412632ae774ae31b0f44fbc629689a2bfdfff72f9ae50a2799f7b3b27e893bbb"

  def cases, do: @cases

  # -- the fixture list ---------------------------------------------------

  def build_all do
    [
      # ruling 1: the placeholder is the longest valid-UTF-8 prefix of the
      # segment's first 80 bytes
      log_only("a-log-line-that-is-not-utf8", <<0x41, 0xFF, 0x42, 0x0A>>),
      log_only("a-malformed-line-cut-inside-a-character", cut_inside_a_character()),
      log_only("a-malformed-line-of-exactly-eighty-bytes", exactly_eighty()),
      # ruling 2: depth 512 parses, 513 is malformed (the event object is depth 1)
      log_only("a-log-line-at-the-nesting-bound", nested(511)),
      log_only("a-log-line-past-the-nesting-bound", nested(512)),
      # ruling 3: a member that is a symbolic link is absent
      linked_member(
        "a-log-that-is-a-symbolic-link",
        "golden-a-fresh-bootstrap-chain",
        "log.jsonl"
      ),
      linked_member(
        "a-manifest-that-is-a-symbolic-link",
        "golden-a-fresh-bootstrap-chain",
        "manifest.json"
      ),
      linked_object("a-cas-object-that-is-a-symbolic-link", "golden-a-fresh-bootstrap-chain", 10),
      # ruling 4: a singleton flag given twice is a usage error
      posture_twice("a-posture-given-twice"),
      # ruling 5: a seq that is not an integer never satisfies seq < s
      string_seq(
        "an-authority-event-whose-seq-is-a-string",
        "a-pin-whose-term-covers-the-act",
        12
      ),
      # ruling 6: two live edges into one key stop the walk there
      second_edge_in(
        "a-successor-named-by-two-live-successions",
        "c-authority-survives-a-key-change-and-narrows-at-every-hop",
        14
      ),
      # ruling 7: a non-string member sorts and prints as q(v)
      actor_id_object("an-actor-id-that-is-an-object", "golden-a-fresh-bootstrap-chain"),
      scope_claim_object("a-scope-claim-that-is-an-object", "declared-epistemic-scope")
    ]
  end

  # -- ruling 1 and 2 inputs ----------------------------------------------

  # 79 ASCII bytes, then U+00E9 (`c3 a9`): 81 bytes whose 80th is the first
  # half of a character, so the placeholder is the 79.
  defp cut_inside_a_character do
    head =
      String.pad_trailing("not JSON; the eightieth byte begins a two-byte character", 79, ".")

    81 = byte_size(head <> "é")
    head <> "é" <> "\n"
  end

  defp exactly_eighty do
    line = String.pad_trailing("not JSON; exactly eighty bytes, taken whole", 80, ".")
    80 = byte_size(line)
    line <> "\n"
  end

  # An event object holding `arrays` nested arrays: depth `arrays + 1`.
  defp nested(arrays) do
    ~s({"seq":1,"x":) <> String.duplicate("[", arrays) <> String.duplicate("]", arrays) <> "}\n"
  end

  # -- case shapes ----------------------------------------------------------

  defp log_only(name, bytes), do: {name, [{"bundle/log.jsonl", bytes}]}

  # The base bundle with one member moved to `outside/` beside the bundle
  # and a relative link left in its place. The bytes are real and reachable
  # by a verifier that follows links, which is the point: the rule is
  # "never followed", not "followed and found wanting".
  defp linked_member(name, base, member) do
    path = "bundle/" <> member

    {name,
     bundle_files(base)
     |> Enum.flat_map(fn
       {^path, bytes} -> [{"outside/" <> member, bytes}, {path, {:link, "../outside/" <> member}}]
       other -> [other]
     end)}
  end

  defp linked_object(name, base, seq) do
    {event, _payload} = Enum.at(pairs(base), seq - 1)
    "sha256:" <> hex = event["payload"]
    rest = String.slice(hex, 2, 62)
    path = "bundle/cas/" <> CAS.relative_path(event["payload"])

    {name,
     bundle_files(base)
     |> Enum.flat_map(fn
       {^path, bytes} ->
         [{"outside/" <> rest, bytes}, {path, {:link, "../../../outside/" <> rest}}]

       other ->
         [other]
     end)}
  end

  defp posture_twice(name) do
    manifest =
      File.read!(
        Path.join([@cases, "a-directory-that-is-not-a-bundle", "bundle", "manifest.json"])
      )

    {name,
     [{"bundle/manifest.json", manifest}, {"args", "--posture\nhouse\n--posture\ncommons\n"}]}
  end

  # Only the log line moves: `seq` becomes the string of itself. The recorded
  # `hash` stays, so the citation to this event still names it, and the
  # chain check reports both the contiguity and the hash.
  defp string_seq(name, base, seq) do
    log = File.read!(Path.join([@cases, base, "bundle", "log.jsonl"]))

    lines =
      log
      |> String.split("\n", trim: true)
      |> List.update_at(seq - 1, fn line ->
        event = Jason.decode!(line)
        ^seq = event["seq"]
        Jason.encode!(Map.put(event, "seq", Integer.to_string(seq)))
      end)

    files =
      bundle_files(base)
      |> Enum.map(fn
        {"bundle/log.jsonl", _} -> {"bundle/log.jsonl", Enum.join(lines, "\n") <> "\n"}
        other -> other
      end)

    trust = File.read!(Path.join([@cases, base, "trust.json"]))
    args = File.read!(Path.join([@cases, base, "args"]))
    {name, files ++ [{"trust.json", trust}, {"args", args}]}
  end

  # A second Succession, inserted right after the real one at `after_seq`
  # and copied from it with only `spec.predecessor` changed: the same
  # successor now has two live incoming edges. The chain is relinked from
  # there and the checkpoint re-signed with the golden node seed.
  defp second_edge_in(name, base, after_seq) do
    {name,
     rebuilt(base, fn pairs ->
       {before, rest} = Enum.split(pairs, after_seq)
       {event, payload} = List.last(before)
       inserted = {event, put_in(payload, ["spec", "predecessor"], @middle_endorser)}
       before ++ [inserted | rest]
     end)}
  end

  defp actor_id_object(name, base) do
    {name,
     rebuilt(base, fn pairs ->
       List.update_at(pairs, -1, fn {event, payload} ->
         {event, put_in(payload, ["actor", "id"], %{})}
       end)
     end)}
  end

  defp scope_claim_object(name, base) do
    [kind_file] =
      Path.wildcard(Path.join([@cases, base, "bundle", "kinds", "vectors.r5e.io_*.json"]))

    kind = kind_file |> File.read!() |> Jason.decode!()

    kind =
      update_in(kind, ["epistemicScope", "claims"], fn claims ->
        claims ++ [%{"claim" => "an object where a sentence belongs"}]
      end)

    relative = "bundle/kinds/" <> Path.basename(kind_file)

    {name,
     bundle_files(base)
     |> Enum.map(fn
       {^relative, _} -> {relative, Jason.encode!(kind)}
       other -> other
     end)}
  end

  # -- rebuilding a chain ---------------------------------------------------

  # `fun` maps the base chain's `[{event, payload}]` to the new one; events
  # after the first change are renumbered from there, re-addressed to their
  # payloads, relinked and re-hashed, and the STH is re-signed. Payload
  # objects the new chain no longer names are dropped so that nothing is
  # left unaccounted for.
  defp rebuilt(base, fun) do
    old = pairs(base)
    new = fun.(old)

    {events, _prev} =
      new
      |> Enum.with_index(1)
      |> Enum.map_reduce("sha256:" <> String.duplicate("0", 64), fn {{event, payload}, seq},
                                                                    prev ->
        bytes = Canonical.encode(payload)

        event =
          event
          |> Map.delete("hash")
          |> Map.put("seq", seq)
          |> Map.put("prev", prev)
          |> Map.put("payload", Canonical.hash_bytes(bytes))

        event = Map.put(event, "hash", Chain.recompute_hash(event))
        {{event, bytes}, event["hash"]}
      end)

    log = Enum.map_join(events, "\n", fn {event, _} -> Jason.encode!(event) end) <> "\n"

    objects =
      for {event, bytes} <- events,
          do: {"bundle/cas/" <> CAS.relative_path(event["payload"]), bytes}

    named = MapSet.new(objects, &elem(&1, 0))
    old_objects = for {event, _} <- old, do: "bundle/cas/" <> CAS.relative_path(event["payload"])

    manifest =
      Path.join([@cases, base, "bundle", "manifest.json"]) |> File.read!() |> Jason.decode!()

    leaves = Enum.map(events, fn {event, _} -> event["hash"] end)
    {last, _} = List.last(events)

    claim =
      manifest["checkpoint"]["checkpoint"]
      |> Map.put("chainHead", last["hash"])
      |> Map.put("merkleRoot", Merkle.hex(Merkle.root(leaves)))
      |> Map.put("treeSize", length(events))

    cp = manifest["checkpoint"]["envelope"]
    cp_bytes = Canonical.encode(claim)

    cp_sig =
      :crypto.sign(:eddsa, :none, DSSE.pae(cp["payloadType"], cp_bytes), [@node_private, :ed25519])

    cp =
      cp
      |> Map.put("payload", Base.encode64(cp_bytes))
      |> put_in(["signatures", Access.at(0), "sig"], Base.encode64(cp_sig))

    manifest =
      manifest
      |> put_in(["checkpoint", "checkpoint"], claim)
      |> put_in(["checkpoint", "envelope"], cp)
      |> Map.put("events", length(events))
      |> Map.put("objects", length(events))

    bundle_files(base)
    |> Enum.reject(fn {path, _} -> path in old_objects and path not in named end)
    |> Enum.reject(fn {path, _} ->
      path in ["bundle/log.jsonl", "bundle/manifest.json"] or MapSet.member?(named, path)
    end)
    |> Kernel.++([{"bundle/log.jsonl", log}, {"bundle/manifest.json", Jason.encode!(manifest)}])
    |> Kernel.++(objects)
    |> Enum.sort()
  end

  # -- reading a base case ---------------------------------------------------

  defp pairs(base) do
    bundle = Path.join([@cases, base, "bundle"])
    {:ok, events} = Chain.read_log(Path.join(bundle, "log.jsonl"))

    for event <- events do
      payload =
        Path.join([bundle, "cas", CAS.relative_path(event["payload"])])
        |> File.read!()
        |> Jason.decode!()

      {event, payload}
    end
  end

  # Every regular file under the base case's `bundle/`, as `{relative, bytes}`.
  defp bundle_files(base) do
    root = Path.join(@cases, base)

    Path.wildcard(Path.join(root, "bundle/**/*"), match_dot: true)
    |> Enum.filter(&File.regular?/1)
    |> Enum.sort()
    |> Enum.map(&{Path.relative_to(&1, root), File.read!(&1)})
  end

  # -- writing or checking ----------------------------------------------------

  # `files` is `[{relative, bytes | {:link, target}}]`. A case that exists
  # must hold exactly these bytes and these links; one that does not is
  # created. READMEs are written by hand, not here.
  def check_or_create({name, files}) do
    dir = Path.join(@cases, name)
    exists = File.dir?(dir)

    for {relative, content} <- files do
      path = Path.join(dir, relative)

      case {exists, content} do
        {true, {:link, target}} ->
          {:ok, ^target} = File.read_link(path)

        {true, bytes} ->
          if File.read!(path) != bytes, do: raise("fixture differs: #{name}/#{relative}")

        {false, {:link, target}} ->
          File.mkdir_p!(Path.dirname(path))
          File.ln_s!(target, path)

        {false, bytes} ->
          File.mkdir_p!(Path.dirname(path))
          File.write!(path, bytes)
      end
    end

    if exists, do: "checked #{name}", else: "created #{name}"
  end
end

for fixture <- RecurseVerify.Conformance.Spec07R2.build_all() do
  IO.puts(RecurseVerify.Conformance.Spec07R2.check_or_create(fixture))
end

IO.puts("spec/07 r2 fixture bytes checked; record expected reports only after reviewing them")
