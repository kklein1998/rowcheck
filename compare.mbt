///|
/// The delimiter of each input is explicit. Field contents are never guessed.
pub struct Options {
  before_sep : Char
  after_sep : Char
  ignore : Array[String]
  rename_after : Array[(String, String)]
}

///|
pub fn Options::new(
  before_sep~ : Char = ',',
  after_sep~ : Char = ',',
  ignore~ : Array[String] = [],
  rename_after~ : Array[(String, String)] = [],
) -> Options {
  {
    before_sep,
    after_sep,
    ignore: ignore.copy(),
    rename_after: rename_after.copy(),
  }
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
/// An occurrence match records locations only. Equal copies use input order.
#derive(ToJson)
pub struct Matched {
  before : Position
  after : Position
}

///|
/// A trace uses tuple keys, even for a single column.
#derive(ToJson)
pub struct Audit {
  report : Comparison[Array[String]]
  matched : Array[Matched]
}

///|
/// Index the right input backwards so a pop consumes the earliest unused copy.
/// The boolean mask preserves the order of unmatched rows without a second map.
fn cancel(
  left : Array[Row],
  right : Array[Row],
  matches : Array[Matched]?,
) -> (Array[Row], Array[Row]) {
  let slots : Map[Array[String], Array[Int32]] = Map([])
  let mut i = right.length()
  while i > 0 {
    i -= 1
    slots.get_or_init(right[i].cells, () => []).push(i)
  }
  let used = FixedArray::make(right.length(), false)
  let old = []
  for row in left {
    guard slots.get(row.cells) is Some(indices) && indices.pop() is Some(j) else {
      old.push(row)
      continue
    }
    used[j] = true
    if matches is Some(out) {
      out.push({ before: row.at, after: right[j].at, })
    }
  }
  let fresh = []
  for idx, row in right {
    if !used[idx] {
      fresh.push(row)
    }
  }
  (old, fresh)
}

///|
/// List the input locations of canceled rows, in original left-hand order.
pub fn audit(
  before : String,
  after : String,
  keys~ : Array[String],
  options~ : Options = Options::new(),
) -> Audit raise InputError {
  let matched = []
  let report = reconcile(
    before,
    after,
    keys,
    options,
    part => part,
    Some(matched),
  )
  { report, matched, }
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
  reconcile(before, after, [key], options, part => part[0], None)
}

///|
/// Compare tuples in the requested column order, without joining field values.
pub fn compare_keys(
  before : String,
  after : String,
  keys~ : Array[String],
  options~ : Options = Options::new(),
) -> Comparison[Array[String]] raise InputError {
  reconcile(before, after, keys, options, part => part, None)
}

///|
/// Both consumers use the same schema alignment and validation.
fn pair_rows(
  before : String,
  after : String,
  keys : Array[String],
  options : Options,
  accept_left : (Row) -> Unit,
  accept_right : (Row) -> Unit,
) -> (Array[String], Array[Int32]) raise InputError {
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
  let (columns, index) = scan_table(
    before,
    "before",
    keys,
    options.before_sep,
    excluded,
    [],
    None,
    accept_left,
  )
  ignore(
    scan_table(
      after,
      "after",
      keys,
      options.after_sep,
      excluded,
      options.rename_after,
      Some(columns),
      accept_right,
    ),
  )
  (columns, keys.map(k => index[k]))
}

///|
fn[K] reconcile(
  before : String,
  after : String,
  keys : Array[String],
  options : Options,
  present : (Array[String]) -> K,
  matches : Array[Matched]?,
) -> Comparison[K] raise InputError {
  let before_rows = []
  let after_rows = []
  let (columns, indices) = pair_rows(
    before,
    after,
    keys,
    options,
    row => before_rows.push(row),
    row => after_rows.push(row),
  )
  let (old, fresh) = cancel(before_rows, after_rows, matches)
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
    unchanged: before_rows.length() - old.length(),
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
