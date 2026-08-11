import Hammer

register_option benchmark.profile : String := {
  defValue := "crush-only"
  descr := "Benchmark profile: auto-only, crush-only, aesop-auto, or aesop-crush"
}

open Lean Elab Tactic

private def runBenchmarkHammer (premises : TSyntaxArray `term) : TacticM Unit := do
  let profile := benchmark.profile.get (← getOptions)
  let tactic ←
    match profile with
    | "auto-only" =>
      `(tactic| hammer [$premises,*] {
        solverTimeout := 5,
        wallclockTimeout := 5,
        disableAesop := true,
        disableGrind := true,
        disableSmt := true,
        disableCrush := true,
        duperPremises := 0,
        parallelism := false
      })
    | "crush-only" =>
      `(tactic| hammer [$premises,*] {
        solverTimeout := 5,
        wallclockTimeout := 5,
        disableAesop := true,
        disableDuper := true,
        disableGrind := true,
        disableSmt := true,
        crushPremises := 0,
        parallelism := false
      })
    | "aesop-auto" =>
      `(tactic| hammer [$premises,*] {
        solverTimeout := 5,
        wallclockTimeout := 5,
        disableGrind := true,
        disableSmt := true,
        disableCrush := true,
        aesopPremises := 0,
        duperPremises := 0,
        parallelism := true
      })
    | "aesop-crush" =>
      `(tactic| hammer [$premises,*] {
        solverTimeout := 5,
        wallclockTimeout := 5,
        disableDuper := true,
        disableGrind := true,
        disableSmt := true,
        aesopPremises := 0,
        crushPremises := 0,
        parallelism := true
      })
    | _ =>
      throwError "unknown benchmark.profile {profile}"
  let start ← IO.monoMsNow
  try
    evalTactic tactic
    logInfo m!"BENCHMARK_MS={(← IO.monoMsNow) - start}"
  catch e =>
    logInfo m!"BENCHMARK_MS={(← IO.monoMsNow) - start}"
    throw e

syntax "benchmark_hammer" : tactic
syntax "benchmark_hammer" "[" term,* "]" : tactic

elab_rules : tactic
  | `(tactic| benchmark_hammer) => runBenchmarkHammer #[]
  | `(tactic| benchmark_hammer [$premises,*]) =>
    runBenchmarkHammer premises
