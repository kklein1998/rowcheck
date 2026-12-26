///|
/// Counts only. One unresolved group can cover different numbers of input rows.
#derive(ToJson)
pub struct Summary {
  before_rows : Int32
  after_rows : Int32
  unchanged : Int32
  added : Int32
  removed : Int32
  changed : Int32
  changed_fields : Int32
  conflict_groups : Int32
  conflict_before : Int32
  conflict_after : Int32
}

///|
/// Summarize a fresh report without embedding column names, key values or cells.
pub fn[K] Comparison::summary(self : Comparison[K]) -> Summary {
  let mut conflict_before = 0
  let mut conflict_after = 0
  let mut changed_fields = 0
  for group in self.conflicts {
    conflict_before += group.before.length()
    conflict_after += group.after.length()
  }
  for change in self.changed {
    changed_fields += change.fields.length()
  }
  let common = self.unchanged + self.changed.length()
  {
    before_rows: common + self.removed.length() + conflict_before,
    after_rows: common + self.added.length() + conflict_after,
    unchanged: self.unchanged,
    added: self.added.length(),
    removed: self.removed.length(),
    changed: self.changed.length(),
    changed_fields,
    conflict_groups: self.conflicts.length(),
    conflict_before,
    conflict_after,
  }
}

///|
/// Any unresolved group counts as a difference, even with equal row counts.
pub fn[K] Comparison::has_differences(self : Comparison[K]) -> Bool {
  !self.added.is_empty() ||
  !self.removed.is_empty() ||
  !self.changed.is_empty() ||
  !self.conflicts.is_empty()
}
