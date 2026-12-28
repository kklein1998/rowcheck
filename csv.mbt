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
fn scan_csv(
  text : String,
  side : String,
  separator : Char,
  emit : (Row) -> Unit raise InputError,
) -> Unit raise InputError {
  let mut record = 0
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
        emit({ at: { record, line: start, }, cells, })
        record += 1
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
    emit({ at: { record, line: start, }, cells, })
  }
}

///|
/// Resolve names simultaneously. Neither duplicate input nor duplicate target
/// columns can be made unambiguous by hiding a column afterwards.
fn header_index(
  names : Array[String],
  side : String,
) -> Map[String, Int32] raise InputError {
  let index : Map[String, Int32] = Map([])
  for i, name in names {
    if name.trim().is_empty() {
      raise Invalid("\{side}: blank header at column \{i + 1}")
    }
    if index.contains(name) {
      raise Invalid("\{side}: duplicate header \{Json(name).stringify()}")
    }
    index[name] = i
  }
  index
}

///|
fn scan_table(
  text : String,
  side : String,
  keys : Array[String],
  separator : Char,
  excluded : Map[String, Bool],
  rename : Array[(String, String)],
  align : Array[String]?,
  consume : (Row) -> Unit,
) -> (Array[String], Map[String, Int32]) raise InputError {
  if separator == '"' ||
    separator == '\n' ||
    separator == '\r' ||
    separator == '\u{feff}' ||
    separator == '\u{0}' {
    raise Invalid("\{side}: invalid delimiter")
  }
  let mut names : Array[String] = []
  let mut order : Array[Int32] = []
  let mut visible : Array[String] = []
  let mut key_indices : Array[Int32] = []
  let mut plain = false
  let visible_index : Map[String, Int32] = Map([])
  scan_csv(text, side, separator, row => {
    if row.at.record == 0 {
      let raw = header_index(row.cells, side)
      let (columns, index) = if rename.is_empty() {
        (row.cells, raw)
      } else {
        let names = row.cells.copy()
        let seen : Map[String, Bool] = Map([])
        for item in rename {
          let (source, target) = item
          guard raw.get(source) is Some(i) else {
            raise Invalid(
              "\{side}: missing rename source \{Json(source).stringify()}",
            )
          }
          if seen.contains(source) {
            raise Invalid(
              "\{side}: repeated rename source \{Json(source).stringify()}",
            )
          }
          seen[source] = true
          names[i] = target
        }
        (names, header_index(names, side))
      }
      key_indices = keys.map(key => {
        guard index.get(key) is Some(k) else {
          raise Invalid("\{side}: missing key column \{Json(key).stringify()}")
        }
        k
      })

      names = columns
      // Verify the original width first. An ignored field can't hide a broken row.
      for name, _ in excluded {
        if !index.contains(name) {
          raise Invalid(
            "\{side}: missing ignored column \{Json(name).stringify()}",
          )
        }
      }

      let shown = names.filter(name => !excluded.contains(name))
      visible = align.unwrap_or(shown)
      order = visible.map(name => {
        guard index.get(name) is Some(i) else {
          raise Invalid("\{side}: missing column \{Json(name).stringify()}")
        }
        i
      })
      if visible.length() != shown.length() {
        raise Invalid("\{side}: unexpected extra columns")
      }
      plain = excluded.is_empty() && names == visible
      for i, name in visible {
        visible_index[name] = i
      }
    } else {
      if row.cells.length() != names.length() {
        raise Invalid(
          "\{side} line \{row.at.line}: expected \{names.length()} fields, found \{row.cells.length()}",
        )
      }
      for k in key_indices {
        if row.cells[k].trim().is_empty() {
          raise Invalid(
            "\{side} line \{row.at.line}: blank key in \{Json(names[k]).stringify()}",
          )
        }
      }

      if plain {
        consume(row)
      } else {
        consume({ at: row.at, cells: order.map(i => row.cells[i]), })
      }
    }
  })
  if names.is_empty() {
    raise Invalid("\{side}: missing header")
  }
  (visible, visible_index)
}
