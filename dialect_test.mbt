///|
test "read CSV and tabular exports with different delimiters" {
  let old = "id,label,n\n1,\"a,b\",1\n2,\"a\tb\",2\n3,\"multi\nline\",03\n"
  let fresh = "n\tid\tlabel\r\n1\t1\ta,b\r\n2\t2\t\"a\tb\"\r\n04\t3\t\"multi\nline\"\r\n"
  let r = @rowcheck.compare(
    old,
    fresh,
    key="id",
    options=@rowcheck.Options::new(after_sep='\t'),
  )
  assert_eq(r.unchanged, 2)
  assert_eq(r.changed[0].fields[0].before, "03")
  assert_eq(r.changed[0].fields[0].after, "04")
  assert_eq(r.changed[0].after.line, 4)
}

///|
test "semicolon and pipe formats retain quoted separators and newlines" {
  let a = "\u{feff}shop;id;v\nS;1;\"a;b\"\nS;2;P|9\n"
  let b = "v|id|shop\na;b|1|S\n\"P|9\"|2|S\n"
  let r = @rowcheck.compare_keys(
    a,
    b,
    keys=["shop", "id"],
    options=@rowcheck.Options::new(before_sep=';', after_sep='|'),
  )
  assert_eq(r.unchanged, 2)
  assert_true(r.conflicts.is_empty())
}

///|
test "a delimiter cannot replace a quote, a record boundary or the BOM" {
  for sep in ['"', '\r', '\n', '\u{feff}', '\u{0}'] {
    let _ = @rowcheck.compare(
      "id\n1",
      "id\n1",
      key="id",
      options=@rowcheck.Options::new(after_sep=sep),
    ) catch {
      @rowcheck.Invalid(m) => {
        assert_eq(m, "after: invalid delimiter")
        continue
      }
    }
    fail("accepted unsafe delimiter")
  }
}
