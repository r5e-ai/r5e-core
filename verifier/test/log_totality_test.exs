defmodule RecurseVerify.LogTotalityTest do
  use ExUnit.Case, async: true

  test "non-object JSON log entries are malformed events, never process crashes" do
    for value <- [nil, [], [1], 7, true, "text"] do
      dest = Path.join(System.tmp_dir!(), "r5e-log-shape-#{System.unique_integer([:positive])}")
      File.mkdir_p!(dest)

      try do
        File.write!(Path.join(dest, "log.jsonl"), Jason.encode!(value) <> "\n")

        assert {:ok, [%{"malformed" => _, "seq" => nil}]} =
                 RecurseVerify.Chain.read_log(Path.join(dest, "log.jsonl"))

        assert {:ok, report} = RecurseVerify.run(dest)
        assert report.findings != []
      after
        File.rm_rf!(dest)
      end
    end
  end
end
