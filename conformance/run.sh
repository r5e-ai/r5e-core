#!/bin/sh
# r5e verifier conformance runner (spec/07 §11).
#
#   ./run.sh [--record] <verifier-command> [args...]
#
# Runs the command over every case under cases/, compares its standard
# output and exit status against the recorded ones byte for byte, prints
# a table, and exits non-zero if any case differs.
#
#   ./run.sh ../verifier/recurse_verify
#   ./run.sh python3 /path/to/my_verifier.py
#
# The command is invoked as
#
#   <verifier-command> <abs>/cases/<case>/bundle <the case's args>
#
# where the case's `args` file holds one argument per line and the token
# %case% is replaced by the absolute path of the case directory. A case
# with no `args` file takes no flags.
#
# `--record` writes expected.txt, expected.err and exit instead of
# comparing them. It is how the reference's answers were recorded; it is
# not how a candidate is tested.
#
# What is compared, and why exactly this:
#
#   * **standard output**, byte for byte, after one normalisation: the
#     paths the runner passed in. A report quotes back the arguments it
#     was given — the bundle in the header line, a `--prior` that could
#     not be read, a trust file — and those are where the case happens to
#     live on this disk. So `<case>/bundle` becomes `<bundle>` and the
#     case directory becomes `<case>`, everywhere they appear, in
#     standard output and standard error alike. Nothing else is
#     normalised, and in particular no timestamp, key id or hash is: they
#     are inputs to the report, and a verifier that gets one wrong has
#     got the report wrong.
#   * **the exit status**, exactly: 0 no findings, 1 findings, 2 unusable
#     input.
#   * **standard error**, by containment when the case records one: each
#     recorded line must appear in it. Standard error is not the report,
#     and a runtime is entitled to write its own diagnostics there — the
#     reference escript does, on some Erlang versions. The recorded lines
#     are the ones the verifier writes as its own, recognised by the two
#     prefixes spec/07 §9 gives them: `recurse_verify: ` and `usage: `.

set -u

RECORD=0
if [ "${1:-}" = "--record" ]; then
  RECORD=1
  shift
fi

if [ "$#" -eq 0 ]; then
  echo "usage: run.sh [--record] <verifier-command> [args...]" >&2
  exit 2
fi

here=$(cd "$(dirname "$0")" && pwd)
cases_dir="$here/cases"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The verifier command may be several words, and the per-case loop needs
# "$@" for the case's own arguments — so the command is parked in a file,
# one word per line, and read back for every case.
: > "$tmp/cmd"
for word in "$@"; do
  printf '%s\n' "$word" >> "$tmp/cmd"
done

run_case() {
  _case=$1
  _out=$2
  _err=$3

  set --
  while IFS= read -r _word; do
    set -- "$@" "$_word"
  done < "$tmp/cmd"

  set -- "$@" "$_case/bundle"

  if [ -f "$_case/args" ]; then
    while IFS= read -r _line || [ -n "$_line" ]; do
      set -- "$@" "$(printf '%s' "$_line" | sed "s|%case%|$_case|g")"
    done < "$_case/args"
  fi

  "$@" > "$_out" 2> "$_err"
  echo $?
}

pass=0
fail=0
failed=""

printf '%-52s %-9s %-6s %s\n' "case" "exit" "stdout" "stderr"
printf '%s\n' "--------------------------------------------------------------------------------"

for case_dir in "$cases_dir"/*/; do
  case_dir=${case_dir%/}
  name=$(basename "$case_dir")
  [ -d "$case_dir/bundle" ] || continue

  status=$(run_case "$case_dir" "$tmp/out" "$tmp/err")
  sed -e "s|$case_dir/bundle|<bundle>|g" -e "s|$case_dir|<case>|g" \
    "$tmp/out" > "$tmp/out.norm"
  sed -e "s|$case_dir/bundle|<bundle>|g" -e "s|$case_dir|<case>|g" \
    "$tmp/err" > "$tmp/err.norm"

  if [ "$RECORD" = "1" ]; then
    cp "$tmp/out.norm" "$case_dir/expected.txt"
    printf '%s\n' "$status" > "$case_dir/exit"
    rm -f "$case_dir/expected.err"
    if [ "$status" = "2" ]; then
      grep -E '^(recurse_verify|usage): ' "$tmp/err.norm" > "$case_dir/expected.err" ||
        cp "$tmp/err.norm" "$case_dir/expected.err"
    fi
    printf '%-52s %-9s %-6s %s\n' "$name" "$status" "recorded" "recorded"
    pass=$((pass + 1))
    continue
  fi

  want_status=$(cat "$case_dir/exit" 2>/dev/null || echo '?')
  if [ "$status" = "$want_status" ]; then
    s_ok="ok"
  else
    s_ok="want $want_status"
  fi

  if cmp -s "$tmp/out.norm" "$case_dir/expected.txt"; then
    o_ok="ok"
  else
    o_ok="DIFF"
  fi

  e_ok="ok"
  if [ -f "$case_dir/expected.err" ]; then
    while IFS= read -r want; do
      [ -n "$want" ] || continue
      grep -Fq -- "$want" "$tmp/err.norm" || e_ok="MISSING"
    done < "$case_dir/expected.err"
  fi

  if [ "$s_ok" = "ok" ] && [ "$o_ok" = "ok" ] && [ "$e_ok" = "ok" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    failed="$failed $name"
  fi

  printf '%-52s %-9s %-6s %s\n' "$name" "$s_ok" "$o_ok" "$e_ok"
done

printf '%s\n' "--------------------------------------------------------------------------------"
printf '%s cases: %s passed, %s failed\n' "$((pass + fail))" "$pass" "$fail"

if [ "$fail" -gt 0 ]; then
  printf 'failed:%s\n' "$failed"
  echo "To see one difference, run the case by hand:"
  echo "  <verifier> $cases_dir/<case>/bundle  # plus the lines of its args file"
  exit 1
fi

exit 0
