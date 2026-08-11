import Benchmark.Harness

example {α : Type} (xs ys zs : List α) :
    (xs ++ ys) ++ zs = xs ++ (ys ++ zs) := by
  benchmark_hammer [List.append_assoc]
