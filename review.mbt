///|
/// One unresolved group, without the grouping key or input values.
/// Each side is a set of candidates. The arrays must not be zipped.
#derive(ToJson)
pub struct ReviewGroup {
  group : Int32
  before : Array[Position]
  after : Array[Position]
}

///|
/// Position-only worklist for reviewers who already have access to the files.
#derive(ToJson)
pub struct Review {
  summary : Summary
  groups : Array[ReviewGroup]
}

///|
/// Group numbers are local to a run and follow the conflict report order.
pub fn[K] Comparison::review(self : Comparison[K]) -> Review {
  let groups = []
  for i, conflict in self.conflicts {
    groups.push(ReviewGroup::{
      group: i + 1,
      before: conflict.before.map(row => row.at),
      after: conflict.after.map(row => row.at),
    })
  }
  { summary: self.summary(), groups, }
}
