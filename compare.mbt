///|
/// The delimiter of each input is explicit. Field contents are never guessed.
pub struct Options {
  before_sep : Char
  after_sep : Char
  ignore : Array[String]
}

///|
pub fn Options::new(
  before_sep~ : Char = ',',
  after_sep~ : Char = ',',
  ignore~ : Array[String] = [],
) -> Options {
  { before_sep, after_sep, ignore: ignore.copy(), }
}

///|
#derive(ToJson)
pub struct FieldChange {
  column : String
  before : String
  after : String
}

///|
#derive(ToJson)
pub struct Modification[K] {
  key : K
  before : Position
  after : Position
  fields : Array[FieldChange]
}

///|
/// All unresolved records stay together. No implied ordering or pairings.
#derive(ToJson)
pub struct Ambiguity[K] {
  key : K
  before : Array[Row]
  after : Array[Row]
}

///|
#derive(ToJson)
pub struct Comparison[K] {
  key_column : K
  columns : Array[String]
  unchanged : Int32
  added : Array[Row]
  removed : Array[Row]
  changed : Array[Modification[K]]
  conflicts : Array[Ambiguity[K]]
}

///|
pub type Change = Modification[String]

///|
pub type Conflict = Ambiguity[String]

///|
pub type Report = Comparison[String]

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
  options~ : Options = Options::new(),
) -> Report raise InputError {
  reconcile(before, after, [key], options, part => part[0])
}

///|
/// Compare tuples in the requested column order, without joining field values.
pub fn compare_keys(
  before : String,
  after : String,
  keys~ : Array[String],
  options~ : Options = Options::new(),
) -> Comparison[Array[String]] raise InputError {
  reconcile(before, after, keys, options, part => part)
}

///|
fn[K] reconcile(
  before : String,
  after : String,
  keys : Array[String],
  options : Options,
  present : (Array[String]) -> K,
) -> Comparison[K] raise InputError {
  if keys.is_empty() {
    raise Invalid("expected at least one key column")
  }
  let seen : Map[String, Bool] = Map([])
  for name in keys {
    if seen.contains(name) {
      raise Invalid("duplicate key column \{Json(name).stringify()}")
    }
    seen[name] = true
  }
  let excluded : Map[String, Bool] = Map([])
  for name in options.ignore {
    if seen.contains(name) {
      raise Invalid("cannot ignore key column \{Json(name).stringify()}")
    }
    if excluded.contains(name) {
      raise Invalid("duplicate ignored column \{Json(name).stringify()}")
    }
    excluded[name] = true
  }
  let left = table(before, "before", keys, options.before_sep, excluded)
  let right = table(after, "after", keys, options.after_sep, excluded)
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
  let indices = keys.map(k => left.index[k])
  fn identity(row : Row) -> Array[String] {
    indices.map(i => row.cells[i])
  }
  let groups : Map[Array[String], (Array[Row], Array[Row])] = Map([])
  for row in old {
    groups.get_or_init(identity(row), () => ([], [])).0.push(row)
  }
  for row in fresh {
    groups.get_or_init(identity(row), () => ([], [])).1.push(row)
  }
  let report : Comparison[K] = {
    key_column: present(keys.copy()),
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
        report.changed.push({
          key: present(id),
          before: a.at,
          after: b.at,
          fields,
        })
      }
      (before, after) =>
        report.conflicts.push({ key: present(id), before, after, })
    }
  }
  report
}
