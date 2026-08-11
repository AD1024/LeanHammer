import Hammer

set_option hammer.solverTimeoutDefault 10
set_option hammer.wallclockTimeoutDefault 10

namespace AutoOnly

example (p q r : Prop) (hpq : p → q) (hqr : q → r) (hp : p) : r := by
  hammer {
    disableAesop := true,
    disableGrind := true,
    disableSmt := true,
    disableCrush := true,
    duperPremises := 0,
    parallelism := false
  }

end AutoOnly

namespace CrushOnly

example (p q r : Prop) (hpq : p → q) (hqr : q → r) (hp : p) : r := by
  hammer {
    disableAesop := true,
    disableDuper := true,
    disableGrind := true,
    disableSmt := true,
    crushPremises := 0,
    parallelism := false
  }

example (x y : Int) (hxy : x ≤ y) (hyx : y ≤ x) : x = y := by
  hammer {
    disableAesop := true,
    disableDuper := true,
    disableGrind := true,
    disableSmt := true,
    crushPremises := 0,
    parallelism := false
  }

end CrushOnly

namespace DefaultPortfolio

example (p q r : Prop) (hpq : p → q) (hqr : q → r) (hp : p) : r := by
  hammer {
    aesopPremises := 0,
    duperPremises := 0,
    grindPremises := 0,
    smtPremises := 0,
    crushPremises := 0
  }

end DefaultPortfolio
