///|
#derive(ToJson)
pub struct FieldChange {
  column : String
  before : String
  after : String
}

///|
#derive(ToJson)
pub struct Change {
  key : String
  before : Position
  after : Position
  fields : Array[FieldChange]
}

///|
/// All unresolved records stay together. No implied ordering or pairings.
#derive(ToJson)
pub struct Conflict {
  key : String
  before : Array[Row]
  after : Array[Row]
}

///|
#derive(ToJson)
pub struct Report {
  key_column : String
  columns : Array[String]
  unchanged : Int32
  added : Array[Row]
  removed : Array[Row]
  changed : Array[Change]
  conflicts : Array[Conflict]
}

///|
/// Count whole rows, including the key. Consume earliest equal copies first.
/// Cell arrays are never mutated. Array equality keeps field boundaries intact.
fn remainder(source : Array[Row], other : Array[Row]) -> Array[Row] {
  let counts : Map[Array[String], Int32] = Map([])
  for row in other {
    counts[row.cells] = counts.get_or_default(row.cells, 0) + 1
  }
  let rest = []
  for row in source {
    let n = counts.get_or_default(row.cells, 0)
    if n > 0 {
      counts[row.cells] = n - 1
    } else {
      rest.push(row)
    }
  }
  rest
}

///|
/// Reconcile two complete CSV strings using a single named column.
/// Only a single residual record on each side can produce field changes.
pub fn compare(
  before : String,
  after : String,
  key~ : String,
) -> Report raise InputError {
  let left = table(before, "before", key)
  let right = table(after, "after", key)
  let columns = left.header
  let order = columns.map(name => {
    guard right.index.get(name) is Some(i) else {
      raise Invalid("after: missing column \{Json(name).stringify()}")
    }
    i
  })
  if right.header.length() != columns.length() {
    raise Invalid("after: unexpected extra columns")
  }
  let aligned = right.rows.map(row => Row::{
    at: row.at,
    cells: order.map(i => row.cells[i]),
  })
  let old = remainder(left.rows, aligned)
  let fresh = remainder(aligned, left.rows)
  let k = left.index[key]
  let groups : Map[String, (Array[Row], Array[Row])] = Map([])
  for row in old {
    groups.get_or_init(row.cells[k], () => ([], [])).0.push(row)
  }
  for row in fresh {
    groups.get_or_init(row.cells[k], () => ([], [])).1.push(row)
  }
  let report : Report = {
    key_column: key,
    columns,
    unchanged: left.rows.length() - old.length(),
    added: [],
    removed: [],
    changed: [],
    conflicts: [],
  }
  for id, group in groups {
    match group {
      ([], rows) => report.added.append(rows[:])
      (rows, []) => report.removed.append(rows[:])
      ([a], [b]) => {
        let fields = []
        for i, column in columns {
          if a.cells[i] != b.cells[i] {
            fields.push({ column, before: a.cells[i], after: b.cells[i], })
          }
        }
        report.changed.push({ key: id, before: a.at, after: b.at, fields, })
      }
      (before, after) => report.conflicts.push({ key: id, before, after, })
    }
  }
  report
}
