# From verifier/: mix run ../conformance/build/denial_upstream_cases.exs
# Creates/checks synthetic evidence inputs, never records expected output.
Code.require_file("adversarial_signatures.exs", __DIR__)
Code.require_file("denial_and_upstream.exs", __DIR__)
alias RecurseVerify.Conformance.DenialAndUpstream, as: Fixtures

for {name, mode} <- Fixtures.cases() ++ Fixtures.wrapper_cases() do
  case_dir = Path.expand("../cases/#{name}", __DIR__)
  dest = Path.join(case_dir, "bundle")

  scratch =
    Path.join(System.tmp_dir!(), "r5e-denial-fixture-#{System.unique_integer([:positive])}")

  try do
    Fixtures.build(scratch, mode)

    if File.dir?(dest) do
      for path <- Path.wildcard(Path.join(scratch, "**/*")), File.regular?(path) do
        relative = Path.relative_to(path, scratch)

        if File.read!(path) != File.read!(Path.join(dest, relative)),
          do: raise("fixture differs: #{name}/#{relative}")
      end
    else
      File.mkdir_p!(case_dir)
      File.cp_r!(scratch, dest)
    end

    explanation =
      if mode in Enum.map(Fixtures.wrapper_cases(), &elem(&1, 1)) do
        "\nAdded for core issue #2 and spec/07 §4.7.1. " <> Fixtures.wrapper_reason(mode) <> "\n"
      else
        ""
      end

    File.write!(
      Path.join(case_dir, "README"),
      "Synthetic evidence probe #{mode}, built by conformance/build/denial_upstream_cases.exs from public golden fixture keys. The node-owned record and checkpoint are rebuilt. This tests the verifier's signature, copied-field, rejected-input or per-layer evidence checks; it does not claim a policy engine ran or that the kernel would admit these records. Expected output is recorded separately.\n" <>
        explanation
    )
  after
    File.rm_rf!(scratch)
  end
end

IO.puts("denial/upstream fixture bytes checked")
