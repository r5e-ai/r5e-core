defmodule RecurseVerify.Chain do
  @moduledoc """
  Verification side of the r5e linear hash chain (spec/01 §2).

  Each event line of `log.jsonl` is a JSON object whose `hash` is the
  sha256 of the canonical encoding of the event without its `hash` field,
  and whose `prev` is the previous event's `hash` (genesis: 64 zero hex).
  The kernel builds events with this same module's `recompute_hash/1`
  semantics; this module is the single source of chain-verification truth.
  """

  @genesis "sha256:" <> String.duplicate("0", 64)

  def genesis, do: @genesis

  @doc "Recompute an event's hash from its canonical encoding."
  @spec recompute_hash(map()) :: String.t()
  def recompute_hash(event), do: event |> Map.delete("hash") |> RecurseVerify.Canonical.hash()

  @doc """
  Verify a full chain. Returns `{:ok, count}` or `{:error, findings}` where
  each finding is `%{seq: n, problem: string}`. Checks per event, in this
  order: `seq` is contiguous from 1, `prev` links to the predecessor, the
  hash recomputes.

  Everything here is asked of a **file somebody handed the reader**, so
  every step has an answer for an event that is not the shape a kernel
  writes: a `seq` that is not the next integer is not contiguous *and*
  does not stop the count (the next event is still expected one further
  on), and an event §8 has no encoding for has no recomputed hash rather
  than raising out of the run.
  """
  @spec verify_events([map()]) :: {:ok, non_neg_integer()} | {:error, [map()]}
  def verify_events(events) do
    {findings, _prev, _expected} =
      Enum.reduce(events, {[], @genesis, 1}, fn event, {findings, prev, expected} ->
        seq = event["seq"]
        expected_hash = RecurseVerify.Canonical.address(Map.delete(event, "hash"))

        findings =
          findings
          |> prepend_if(
            seq != expected,
            %{seq: seq, problem: "seq not contiguous (expected #{expected})"}
          )
          |> prepend_if(
            event["prev"] != prev,
            %{seq: seq, problem: "prev does not link to preceding event hash"}
          )
          |> prepend_if(
            event["hash"] != expected_hash,
            %{
              seq: seq,
              problem:
                "recorded hash #{short(event["hash"])} != recomputed #{short(expected_hash)} " <>
                  "(event bytes were altered after recording)"
            }
          )

        {findings, event["hash"], if(is_integer(seq), do: seq + 1, else: expected + 1)}
      end)

    case findings do
      [] -> {:ok, length(events)}
      _ -> {:error, Enum.reverse(findings)}
    end
  end

  @doc """
  Parse a JSONL log file, read from `path` as given, into events.
  Malformed lines become placeholders (`decode_log/1`). The verifier
  itself does not read the log through here — a bundle member is read
  without following links (`RecurseVerify.Bundle`) and then decoded.
  """
  @spec read_log(Path.t()) :: {:ok, [map()]} | {:error, term()}
  def read_log(path) do
    with {:ok, contents} <- File.read(path), do: {:ok, decode_log(contents)}
  end

  # spec/07 §1.1 (r2 ruling 2): a segment nested deeper than this is a
  # parse failure. The bound is enforced by a pre-scan, never by whatever
  # the JSON library happens to do at some depth: a limit an
  # implementation did not choose is a limit two implementations will
  # not share.
  @max_depth 512

  @doc "spec/07 §1.1's bound on a segment's nesting depth."
  @spec max_depth() :: pos_integer()
  def max_depth, do: @max_depth

  @doc """
  spec/07 §1.1: split on `\\n`, discard empty segments, decode each as
  JSON. A segment that does not parse, is not an object, or is nested
  deeper than `max_depth/0` becomes the placeholder
  `%{"seq" => nil, "malformed" => <the longest valid-UTF-8 prefix of its
  first 80 bytes>}`.
  """
  @spec decode_log(binary()) :: [map()]
  def decode_log(contents) do
    contents
    |> String.split("\n", trim: true)
    |> Enum.map(fn line ->
      with true <- within_depth?(line),
           {:ok, event} when is_map(event) <- Jason.decode(line) do
        event
      else
        _ -> %{"seq" => nil, "malformed" => head(line)}
      end
    end)
  end

  # spec/07 §1.1 (r2 ruling 1): the placeholder carries the **longest
  # prefix of the segment's first 80 bytes that is valid UTF-8**. Bytes
  # rather than characters because the count has to mean the same thing
  # in every language, and the placeholder is inside the recomputed hash
  # — so "80 of what" is an observable rule and not a diagnostic detail.
  # One rule covers both a segment cut inside a multibyte character and a
  # segment carrying bytes that were never UTF-8: the prefix stops at the
  # first byte that is not part of a well-formed character.
  defp head(line), do: line |> binary_part(0, min(byte_size(line), 80)) |> valid_prefix(0)

  defp valid_prefix(bytes, taken) do
    case binary_part(bytes, taken, byte_size(bytes) - taken) do
      <<c::utf8, _::binary>> -> valid_prefix(bytes, taken + byte_size(<<c::utf8>>))
      _ -> binary_part(bytes, 0, taken)
    end
  end

  @doc """
  spec/07 §1.1 (r2 ruling 2): is this segment nested no deeper than
  `max_depth/0`? The event object itself is depth 1. Brackets inside
  strings do not open anything, so the scan tracks strings and escapes.
  """
  @spec within_depth?(binary()) :: boolean()
  def within_depth?(line), do: depth(line, 0, 0, :out) <= @max_depth

  defp depth(_rest, _open, max, _state) when max > @max_depth, do: max
  defp depth(<<>>, _open, max, _state), do: max

  defp depth(<<c, rest::binary>>, open, max, :out) when c in [?{, ?[],
    do: depth(rest, open + 1, max(max, open + 1), :out)

  defp depth(<<c, rest::binary>>, open, max, :out) when c in [?}, ?]],
    do: depth(rest, open - 1, max, :out)

  defp depth(<<?", rest::binary>>, open, max, :out), do: depth(rest, open, max, :in)
  defp depth(<<_, rest::binary>>, open, max, :out), do: depth(rest, open, max, :out)
  defp depth(<<?\\, rest::binary>>, open, max, :in), do: depth(rest, open, max, :escaped)
  defp depth(<<?", rest::binary>>, open, max, :in), do: depth(rest, open, max, :out)
  defp depth(<<_, rest::binary>>, open, max, :in), do: depth(rest, open, max, :in)
  defp depth(<<_, rest::binary>>, open, max, :escaped), do: depth(rest, open, max, :in)

  defp prepend_if(list, true, item), do: [item | list]
  defp prepend_if(list, false, _item), do: list

  defp short(nil), do: "(absent)"
  defp short("sha256:" <> hex), do: "sha256:" <> String.slice(hex, 0, 12) <> "..."
  defp short(other), do: RecurseVerify.Value.q(other)
end
