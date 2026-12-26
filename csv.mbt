///|
/// An input cannot be compared safely if its table structure is ambiguous.
pub suberror InputError {
  Invalid(String)
}

///|
/// A data record is numbered from 1 after the header. Lines include the header.
#derive(ToJson)
pub struct Position {
  record : Int32
  line : Int32
}

///|
/// Values in the report always follow the left table's header order.
#derive(ToJson)
pub struct Row {
  at : Position
  cells : Array[String]
}

///|
priv enum State {
  Start
  Bare
  Quoted
  Closed
}

///|
/// Keep physical lines while reading records, including newlines inside quotes.
fn parse_csv(
  text : String,
  side : String,
  separator : Char,
) -> Array[Row] raise InputError {
  let rows : Array[Row] = []
  let mut cells : Array[String] = []
  let field = StringBuilder()
  let mut state = Start
  let mut line = 1
  let mut start = 1
  let mut previous_cr = false
  let mut first = true
  for c in text {
    if first {
      first = false
      if c == '\u{feff}' {
        continue
      }
    }
    // CRLF counts as a single line break. Quoted values keep both characters.
    if previous_cr && c == '\n' {
      if state is Quoted {
        field.write_char(c)
      }
      previous_cr = false
      continue
    }
    previous_cr = c == '\r'
    let newline = previous_cr || c == '\n'
    if state is Quoted {
      if c == '"' {
        state = Closed
      } else {
        field.write_char(c)
      }
    } else if c == separator || newline {
      cells.push(field.to_string())
      field.reset()
      state = Start
      if newline {
        rows.push({ at: { record: rows.length(), line: start, }, cells, })
        cells = []
        start = line + 1
      }
    } else if c == '"' {
      match state {
        Start => state = Quoted
        Closed => {
          field.write_char('"')
          state = Quoted
        }
        _ => raise Invalid("\{side} line \{line}: quote inside unquoted field")
      }
    } else if state is Closed {
      raise Invalid("\{side} line \{line}: unexpected character after quote")
    } else {
      field.write_char(c)
      state = Bare
    }
    if newline {
      line += 1
    }
  }
  if state is Quoted {
    raise Invalid("\{side} line \{start}: unterminated quoted field")
  }
  if !cells.is_empty() || !(state is Start) {
    cells.push(field.to_string())
    rows.push({ at: { record: rows.length(), line: start, }, cells, })
  }
  rows
}

///|
priv struct Table {
  header : Array[String]
  index : Map[String, Int32]
  rows : Array[Row]
}

///|
fn table(
  text : String,
  side : String,
  keys : Array[String],
  separator : Char,
  excluded : Map[String, Bool],
) -> Table raise InputError {
  if separator == '"' ||
    separator == '\n' ||
    separator == '\r' ||
    separator == '\u{feff}' ||
    separator == '\u{0}' {
    raise Invalid("\{side}: invalid delimiter")
  }
  let records = parse_csv(text, side, separator)
  guard records is [head, ..] else { raise Invalid("\{side}: missing header") }
  let header = head.cells
  let index : Map[String, Int32] = Map([])
  for i, name in header {
    if name.trim().is_empty() {
      raise Invalid("\{side}: blank header at column \{i + 1}")
    }
    if index.contains(name) {
      raise Invalid("\{side}: duplicate header \{Json(name).stringify()}")
    }
    index[name] = i
  }
  let key_indices = keys.map(key => {
    guard index.get(key) is Some(k) else {
      raise Invalid("\{side}: missing key column \{Json(key).stringify()}")
    }
    k
  })
  let rows = records[1:].to_owned()
  for row in rows {
    if row.cells.length() != header.length() {
      raise Invalid(
        "\{side} line \{row.at.line}: expected \{header.length()} fields, found \{row.cells.length()}",
      )
    }
    for k in key_indices {
      if row.cells[k].trim().is_empty() {
        raise Invalid(
          "\{side} line \{row.at.line}: blank key in \{Json(header[k]).stringify()}",
        )
      }
    }
  }
  if excluded.is_empty() {
    return { header, index, rows, }
  }
  // Verify the original width first. An ignored field can't hide a broken row.
  for name, _ in excluded {
    if !index.contains(name) {
      raise Invalid("\{side}: missing ignored column \{Json(name).stringify()}")
    }
  }
  let visible = header.filter(name => !excluded.contains(name))
  let order = visible.map(name => index[name])
  let visible_index : Map[String, Int32] = Map([])
  for i, name in visible {
    visible_index[name] = i
  }
  let projected = rows.map(row => Row::{
    at: row.at,
    cells: order.map(i => row.cells[i]),
  })
  { header: visible, index: visible_index, rows: projected, }
}
