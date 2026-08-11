#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

profiles=(auto-only crush-only aesop-auto aesop-crush)
repeats="${1:-3}"
results="Benchmark/results.tsv"
logs="Benchmark/.logs"

lake build Benchmark.Harness >/dev/null

mkdir -p "$logs"
printf 'profile\tcase\trun\tstatus\tprocess_seconds\ttactic_ms\n' > "$results"

for profile in "${profiles[@]}"; do
  for case_file in Benchmark/Cases/*.lean; do
    case_name="$(basename "$case_file" .lean)"
    for ((run = 1; run <= repeats; run++)); do
      log="$logs/${profile}-${case_name}-${run}.log"
      timing="$logs/${profile}-${case_name}-${run}.time"
      TIMEFORMAT='%R'
      if { time lake env lean "-Dbenchmark.profile=${profile}" "$case_file" >"$log" 2>&1; } 2>"$timing"; then
        status=pass
      else
        status=fail
      fi
      seconds="$(tail -n 1 "$timing")"
      tactic_ms="$(sed -n 's/.*BENCHMARK_MS=\([0-9][0-9]*\).*/\1/p' "$log" | tail -n 1)"
      tactic_ms="${tactic_ms:-0}"
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$profile" "$case_name" "$run" "$status" "$seconds" "$tactic_ms" >> "$results"
      printf '%-12s %-24s run %s: %-4s %6sms tactic, %ss process\n' \
        "$profile" "$case_name" "$run" "$status" "$tactic_ms" "$seconds"
    done
  done
done

printf '\nSummary (excluding import-only case):\n'
awk -F '\t' -v repeats="$repeats" '
  function reportPair(label, left, right,    c, lk, rk, common, leftTotal, rightTotal) {
    for (c in caseNames) {
      lk = left SUBSEP c
      rk = right SUBSEP c
      if (passed[lk] == repeats && passed[rk] == repeats) {
        common += 1
        leftTotal += caseTotal[lk] / caseRuns[lk]
        rightTotal += caseTotal[rk] / caseRuns[rk]
      }
    }
    printf "%-12s %2d common successes, %.1fms %s, %.1fms %s\n",
      label, common, leftTotal / common, left, rightTotal / common, right
  }
  NR > 1 && $2 != "00_import_only" {
    key = $1 SUBSEP $2
    profiles[$1] = 1
    cases[key] = 1
    caseNames[$2] = 1
    caseTotal[key] += $6
    caseRuns[key] += 1
    total[$1] += $6
    runs[$1] += 1
    if ($4 == "pass") {
      passed[key] += 1
      successTotal[$1] += $6
      successRuns[$1] += 1
    }
  }
  END {
    for (profile in profiles) {
      solved = 0
      count = 0
      for (key in cases) {
        split(key, parts, SUBSEP)
        if (parts[1] == profile) {
          count += 1
          if (passed[key] == repeats) solved += 1
        }
      }
      printf "%-12s %2d/%2d solved, %.1fms all-case mean, %.1fms successful-run mean\n",
        profile, solved, count, total[profile] / runs[profile],
        successTotal[profile] / successRuns[profile]
    }
    print ""
    reportPair("direct", "auto-only", "crush-only")
    reportPair("with-aesop", "aesop-auto", "aesop-crush")
  }
' "$results"
