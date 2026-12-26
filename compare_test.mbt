///|
test "column and row reordering, BOM, escaped quotes and multiline values" {
  let a = "\u{feff}编号,品名,备注\r\n001,茶,\"第一行\r\n第二行,含\"\"签\"\"\"\r\n01,袋,\r\n"
  let b = "备注,编号,品名\n\"\",01,袋\n\"第一行\r\n第二行,含\"\"签\"\"\",001,茶"
  let r = @rowcheck.compare(a, b, key="编号")
  assert_eq(r.unchanged, 2)
  assert_eq(r.columns, ["编号", "品名", "备注"])
  assert_true(r.changed.is_empty() && r.conflicts.is_empty())
  assert_true(r.added.is_empty() && r.removed.is_empty())
}

///|
test "cancel first and compare only the remaining pair using original positions" {
  let a = "id,note,qty\r\n007,\"x\r\ny\",2\r\n007,,02"
  let b = "qty,id,note\n03,007,\"有,货\"\n2,007,\"x\r\ny\""
  let r = @rowcheck.compare(a, b, key="id")
  assert_eq(r.unchanged, 1)
  guard r.changed is [c] else { fail("expected one change") }
  assert_eq(c.key, "007")
  assert_eq([c.before.record, c.before.line, c.after.record, c.after.line], [
    2, 4, 1, 2,
  ])
  assert_eq(c.fields.map(f => [f.column, f.before, f.after]), [
    ["note", "", "有,货"],
    ["qty", "02", "03"],
  ])
  assert_true(r.conflicts.is_empty())
}

///|
test "never claim a match for one-to-many, many-to-one or many-to-many" {
  let a = "id,x\nA,1\nA,2\nB,3\nC,4\nC,5\nC,6"
  let b = "x,id\na,A\nb,B\nc,B\nd,C\n5,C\ne,C"
  let r = @rowcheck.compare(a, b, key="id")
  assert_eq(r.unchanged, 1)
  assert_true(
    r.added.is_empty() && r.removed.is_empty() && r.changed.is_empty(),
  )
  assert_eq(r.conflicts.map(c => c.key), ["A", "B", "C"])
  assert_eq(r.conflicts.map(c => [c.before.length(), c.after.length()]), [
    [2, 1],
    [1, 2],
    [2, 2],
  ])
  let c = r.conflicts[2]
  assert_eq(c.before.map(row => row.at.line), [5, 7])
  assert_eq(c.after.map(row => row.at.line), [5, 7])
  assert_eq(c.after.map(row => row.cells), [["C", "d"], ["C", "e"]])
}

///|
test "identical copies cancel by count, with earliest occurrences consumed first" {
  for i in 0..<5 {
    for j in 0..<5 {
      let a = "k,v\n" + "X,0\n".repeat(i)
      let b = "k,v\n" + "X,0\n".repeat(j)
      let r = @rowcheck.compare(a, b, key="k")
      let common = if i < j { i } else { j }
      assert_eq(r.unchanged, common)
      assert_eq(r.removed.length(), i - common)
      assert_eq(r.added.length(), j - common)
      assert_true(r.changed.is_empty() && r.conflicts.is_empty())
      for n, row in r.removed {
        assert_eq(row.at.line, common + n + 2)
      }
      for n, row in r.added {
        assert_eq(row.at.line, common + n + 2)
      }
    }
  }
}

///|
test "equal copies on one side cannot stand in for a unique source record" {
  let r = @rowcheck.compare("id,x\n1,a\n1,a", "id,x\n1,b", key="id")
  assert_true(r.changed.is_empty())
  assert_eq(r.conflicts.length(), 1)
  assert_eq(r.conflicts[0].before.map(row => row.at.record), [1, 2])
}

///|
test "keys, spaces, leading zeros, empty fields and boundaries stay literal" {
  let a = "id,a,b\n01,,\nK,x|y,z\nS, 1 ,2"
  let b = "a,b,id\n,,1\nx,y|z,K\n1,2,S"
  let r = @rowcheck.compare(a, b, key="id")
  assert_eq(r.unchanged, 0)
  assert_eq(r.removed.map(row => row.cells), [["01", "", ""]])
  assert_eq(r.added.map(row => row.cells), [["1", "", ""]])
  assert_eq(r.changed.map(c => c.key), ["K", "S"])
  assert_eq(r.changed[0].fields.length(), 2)
  assert_eq(r.changed[1].fields[0].before, " 1 ")
}

///|
test "a newline inside quotes is data, including the difference between CRLF and LF" {
  let r = @rowcheck.compare("k,x\rA,\"1\r\n2\"\r", "k,x\nA,\"1\n2\"", key="k")
  guard r.changed is [c] else { fail("expected a literal change") }
  assert_eq(c.fields[0].before, "1\r\n2")
  assert_eq(c.fields[0].after, "1\n2")
}

///|
fn reject(a : String, b : String, reason : String) -> Unit raise {
  let _ = @rowcheck.compare(a, b, key="id") catch {
    @rowcheck.Invalid(message) => {
      assert_true(message.contains(reason), msg=message)
      return
    }
  }
  fail("accepted an unsafe input: \{reason}")
}

///|
test "reject missing or ambiguous schemas and blank keys" {
  let ok = "id,x\n1,a"
  reject("", ok, "before: missing header")
  reject(ok, "x,y\n1,a", "after: missing key column")
  reject("id,id\n1,1", ok, "before: duplicate header")
  reject(ok, "id, \n1,a", "after: blank header")
  reject(ok, "id,y\n1,a", "after: missing column")
  reject(ok, "x,id,y\na,1,c", "after: unexpected extra columns")
  reject("id,x\n,a", ok, "before line 2: blank key")
  reject(ok, "x,id\na,\"  \"", "after line 2: blank key")
}

///|
test "malformed CSV fails with side and physical line" {
  let ok = "id,x"
  reject("id,x\n1,\"a\nb\"\n2", ok, "before line 4: expected 2 fields, found 1")
  reject(ok, "id,x\n1,a,", "after line 2: expected 2 fields, found 3")
  reject("id,x\n1,a\"b", ok, "before line 2: quote inside unquoted field")
  reject(ok, "id,x\n1,\"a\"b", "after line 2: unexpected character after quote")
  reject("id,x\n1,\"a\nb", ok, "before line 2: unterminated quoted field")
}
