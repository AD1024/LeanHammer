# Auto versus crush benchmark

This benchmark compares LeanHammer's existing Lean-auto/Zipperposition/Duper
lane with the experimental lean-crush lane on 20 focused proof obligations.
The cases cover propositional and quantified reasoning, higher-order functions,
arithmetic, inductive types, `BitVec`, `String`, explicit polymorphic premises,
and irrelevant quantified context.

Run the matrix from the repository root:

```bash
./Benchmark/run.sh 3
```

The four profiles are:

- `auto-only`: Lean-auto, Zipperposition, and Duper without Aesop.
- `crush-only`: lean-crush without Aesop.
- `aesop-auto`: LeanHammer's existing Aesop and auto configuration.
- `aesop-crush`: parallel pure Aesop and lean-crush.

Premise selection is disabled for every profile. Explicit premises are identical,
the solver and wall-clock limits are both five seconds, and crush always uses
`crush.trust "reconstruct"`. A crush success therefore requires a kernel-checked
proof and cannot depend on `Crush.crushSorry`.

`results.tsv` records both whole-process time and tactic-local time. Use
`tactic_ms` for speed comparisons: process time is dominated by importing and
starting Lean. The generated `.logs/` directory is intentionally untracked.

This is a focused regression suite, not a representative corpus benchmark. Its
results establish concrete capability differences but should be validated on a
larger external theorem corpus before changing LeanHammer's default portfolio.

## Results

Three sequential repeats on Darwin arm64 with Lean 4.32.2 and Z3 4.15.4 produced:

| Profile | Coverage | Mean successful tactic time |
| --- | ---: | ---: |
| `auto-only` | 8/20 | 164.9 ms |
| `crush-only` | 17/20 | 95.5 ms |
| `aesop-auto` | 14/20 | 108.3 ms |
| `aesop-crush` | 18/20 | 72.1 ms |

Restricting timing to identical solved cases avoids comparing different problem
sets. On the seven direct-lane cases both solve, crush averages 89.3 ms versus
auto's 161.2 ms (44.6% faster). On the 13 cases both Aesop profiles solve,
Aesop+crush averages 59.4 ms versus Aesop+auto's 85.3 ms (30.4% faster).

## Stable capability gaps

The repeated runs expose three crush-only misses:

- `05_skolemization`: the current higher-order encoding does not turn
  `forall x, exists y` into the Lean function witness required by the goal.
- `11_enum_pigeonhole`: the solver reports `unsat`, but reconstruction cannot
  replay the finite-constructor argument without trusting the solver.
- `17_empty`: SMT sorts are nonempty, while Lean's `Empty` is not; this should be
  discharged by Lean elimination before translation rather than encoded as an
  ordinary uninterpreted sort.

Auto uniquely solves the skolemization case. Aesop covers `Empty`, so the
Aesop+crush profile misses only skolemization and enum reconstruction.
