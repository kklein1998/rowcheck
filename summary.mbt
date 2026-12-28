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

///|
/// A residual group needs the values of at most one distinct row per side.
/// Once its multiplicity exceeds one, field comparison is ambiguous.
priv struct Counts {
  mut old : Int32
  mut fresh : Int32
  mut before : Array[String]
  mut after : Array[String]
}

///|
/// Compare without building a detailed report. Retain one balance for each
/// distinct row, including ignored-column projection and header reordering.
/// Input strings are still held in memory.
pub fn summarize(
  before : String,
  after : String,
  keys~ : Array[String],
  options~ : Options = Options::new(),
) -> Summary raise InputError {
  let balance : Map[Array[String], Int32] = Map([])
  let mut before_rows = 0
  let mut after_rows = 0
  let mut unchanged = 0
  let (_, indices) = pair_rows(
    before,
    after,
    keys,
    options,
    row => {
      before_rows += 1
      balance[row.cells] = balance.get(row.cells).unwrap_or(0) + 1
    },
    row => {
      after_rows += 1
      let old = balance.get(row.cells).unwrap_or(0)
      if old > 0 {
        unchanged += 1
      }
      balance[row.cells] = old - 1
    },
  )
  let groups : Map[Array[String], Counts] = Map([])
  for cells, delta in balance {
    if delta == 0 {
      continue
    }
    let id = indices.map(i => cells[i])
    let group = groups.get_or_init(id, () => {
      old: 0,
      fresh: 0,
      before: [],
      after: [],
    })
    if delta > 0 {
      group.old += delta
      group.before = cells
    } else {
      group.fresh -= delta
      group.after = cells
    }
  }
  let mut changed = 0
  let mut changed_fields = 0
  let mut conflict_groups = 0
  let mut conflict_before = 0
  let mut conflict_after = 0
  let mut added = 0
  let mut removed = 0
  for _, group in groups {
    match (group.old, group.fresh) {
      (0, count) => added += count
      (count, 0) => removed += count
      (1, 1) => {
        changed += 1
        for i, cell in group.before {
          if cell != group.after[i] {
            changed_fields += 1
          }
        }
      }
      (x, y) => {
        conflict_groups += 1
        conflict_before += x
        conflict_after += y
      }
    }
  }
  {
    before_rows,
    after_rows,
    unchanged,
    changed,
    changed_fields,
    conflict_groups,
    conflict_before,
    conflict_after,
    added,
    removed,
  }
}

///|
/// True if at least one occurrence did not cancel.
pub fn Summary::has_differences(self : Summary) -> Bool {
  self.unchanged != self.before_rows || self.unchanged != self.after_rows
}
