import gleeunit
import site_controller.{Build, KnownBad, UpToDate, decide, stale_releases}

pub fn main() -> Nil {
  gleeunit.main()
}

pub fn decide_test() {
  assert decide(fetched: "b", revision: "b", failed: "", release_exists: True)
    == UpToDate
  // A lost release or revision file rebuilds.
  assert decide(fetched: "b", revision: "b", failed: "", release_exists: False)
    == Build
  assert decide(fetched: "b", revision: "", failed: "", release_exists: False)
    == Build
  // A failed commit waits for a new one; a new one builds.
  assert decide(fetched: "b", revision: "a", failed: "b", release_exists: False)
    == KnownBad
  assert decide(fetched: "c", revision: "a", failed: "b", release_exists: False)
    == Build
}

pub fn stale_releases_test() {
  assert stale_releases(["a", "b", "c"], new: "c", previous: "b") == ["a"]
  assert stale_releases(["c"], new: "c", previous: "") == []
}
