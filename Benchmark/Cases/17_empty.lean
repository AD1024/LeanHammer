import Benchmark.Harness

example (x y : Empty) : x = y := by
  benchmark_hammer
