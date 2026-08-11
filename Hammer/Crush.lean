import Crush
import Aesop
import Hammer.Options
import Hammer.Errors
import Hammer.ParallelismUtil

open Lean Parser Elab Term Meta Tactic Syntax

namespace HammerCore

private def mkCrushTacticSource
    (premises : Syntax.TSepArray `term ",") (includeLCtx : Bool)
    (configOptions : ConfigurationOptions) : String :=
  let premiseHints := premises.getElems.map fun premise =>
    premise.raw.reprint.getD (toString premise)
  let hints := if includeLCtx then #["*"] ++ premiseHints else premiseHints
  let call := s!"crush [{String.intercalate ", " hints.toList}]"
  s!"set_option crush.timeout {configOptions.solverTimeout} in\n\
     set_option crush.trust \"reconstruct\" in\n\
     {call}"

private def addCrushSuggestion
    (stxRef : Syntax) (preprocessing : Array (TSyntax `tactic))
    (crushSource : String) : TacticM Unit := do
  let preprocessingSources ← preprocessing.mapM fun tactic => do
    let fmt ← PrettyPrinter.ppCategory `tactic tactic
    pure (fmt.pretty (indent := 0) (column := 0))
  let source := String.intercalate "\n" (preprocessingSources.toList ++ [crushSource])
  Lean.Meta.Tactic.TryThis.addSuggestion stxRef {
    suggestion := .string source
    messageData? := some source
    toCodeActionTitle? := some fun _ => "Replace hammer with the proof it found"
    preInfo? := "  "
  } (header := "Try this:\n")

private def elabCrushHints
    (goal : MVarId) (premises : Syntax.TSepArray `term ",")
    (includeLCtx : Bool) : TacticM Crush.Hints := goal.withContext do
  let terms ← premises.getElems.mapM fun premise => do
    let proof ← Term.elabTerm premise none
    Term.synthesizeSyntheticMVarsNoPostponing
    let proof ← instantiateMVars proof
    let descr := (premise.reprint.getD "hint").trimAscii.toString
    pure (proof, s!"hint {descr}")
  pure {
    terms
    allHyps := includeLCtx
    allowPremiseSelection := false
  }

/--
Run crush with Hammer's preprocessing and selected premises.

Reconstruction is mandatory here: a Hammer success must produce a kernel-checked
proof rather than depend on `Crush.crushSorry`.
-/
def crushPipeline
    (stxRef : Syntax)
    (simpLemmas : Syntax.TSepArray
      [`Lean.Parser.Tactic.simpErase, `Lean.Parser.Tactic.simpLemma] ",")
    (premises : Syntax.TSepArray `term ",") (includeLCtx : Bool)
    (configOptions : ConfigurationOptions) : TacticM Unit := do
  let preprocessingSuggestion ←
    tryCatchRuntimeEx (do
      match configOptions.preprocessing with
      | Preprocessing.no_preprocessing => pure #[]
      | Preprocessing.aesop =>
        throwError "{decl_name%} :: Aesop preprocessing is not compatible with {decl_name%}"
      | Preprocessing.simp_target =>
        let goalsBeforeSimpCall ← getGoals
        evalTactic (← `(tactic| simp [$simpLemmas,*]))
        let goalsAfterSimpCall ← getGoals
        if goalsBeforeSimpCall != goalsAfterSimpCall then
          pure #[(← `(tactic| simp [$simpLemmas,*]))]
        else
          pure #[]
      | Preprocessing.simp_all =>
        let goalsBeforeSimpCall ← getGoals
        evalTactic (← `(tactic| simp_all [$simpLemmas,*]))
        let goalsAfterSimpCall ← getGoals
        if goalsBeforeSimpCall != goalsAfterSimpCall then
          pure #[(← `(tactic| simp_all [$simpLemmas,*]))]
        else
          pure #[])
      (fun e => do
        let eStr ← e.toMessageData.toString
        if eStr == "simp made no progress" || eStr == "simp_all made no progress" then
          pure #[]
        else
          throwSimpPreprocessingError e)

  if (← getUnsolvedGoals).isEmpty then
    let tacticSeq ← `(tacticSeq| $preprocessingSuggestion*)
    Aesop.addTryThisTacticSeqSuggestion stxRef tacticSeq (← getRef)
    return

  let crushSource := mkCrushTacticSource premises includeLCtx configOptions
  let originalGoal ← getMainGoal
  let envBeforeCrush ← getEnv
  let freshGoal ← mkFreshExprSyntheticOpaqueMVar (← getMainTarget)
  let (_, crushGoal) ← freshGoal.mvarId!.intros
  replaceMainGoal [crushGoal]
  let hints ← elabCrushHints crushGoal premises includeLCtx
  let cfg := {
    Crush.Config.ofOptions (← getOptions) with
    timeout := configOptions.solverTimeout
    trust := .reconstruct
    premises := false
  }
  Crush.runCrush crushGoal cfg hints
  unless (← getUnsolvedGoals).isEmpty do
    throwError "crush did not close the goal"
  let proof ← instantiateMVars freshGoal
  let proof ← Hammer.Util.inlineFreshProofs envBeforeCrush proof
  if ← Hammer.Util.proofExprIncomplete proof then
    throwError "crush produced an incomplete proof"
  if (proof.find? fun
      | .const name _ => name == ``Crush.crushSorry
      | _ => false).isSome then
    throwError "crush reconstruction used Crush.crushSorry"
  originalGoal.assign proof
  addCrushSuggestion stxRef preprocessingSuggestion crushSource

end HammerCore
