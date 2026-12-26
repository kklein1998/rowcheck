///|
test "skip volatile metadata before cancellation even with reordered headers" {
  let a = "at,id,v,operator\n9,A,1,reader-a\n8,A,2,reader-b\n8,B,3,reader-a\n8,C,3,reader-c"
  let b = "v,operator,id,at\n4,reader-d,A,11\n1,reader-e,A,11\n3,reader-f,B,11\n3,reader-g,D,12"
  let r = @rowcheck.compare(
    a,
    b,
    key="id",
    options=@rowcheck.Options::new(ignore=["operator", "at"]),
  )
  assert_eq(r.unchanged, 2)
  assert_eq(r.columns, ["id", "v"])
  assert_eq(r.removed[0].cells, ["C", "3"])
  assert_eq(r.added[0].cells, ["D", "3"])
  assert_eq(r.changed[0].before.line, 3)
  assert_eq(r.changed[0].after.line, 2)
  assert_eq(r.changed[0].fields.length(), 1)
  assert_eq(r.changed[0].fields[0].column, "v")
  let serialized = Json(r).stringify()
  assert_false(serialized.contains("reader-"))
  assert_false(serialized.contains("operator"))
}

///|
test "a conflict retains locations but no ignored cells" {
  let r = @rowcheck.compare_keys(
    "batch,s,id,n\ns1,A,0,1\ns2,A,0,2",
    "s,id,n,batch\nA,0,3,s3",
    keys=["s", "id"],
    options=@rowcheck.Options::new(ignore=["batch"]),
  )
  guard r.conflicts is [c] else { fail("expected an unresolved group") }
  assert_eq(c.key, ["A", "0"])
  assert_eq(c.before[1].cells, ["A", "0", "2"])
  assert_eq(c.before[1].at.line, 3)
  assert_eq(c.after[0].cells, ["A", "0", "3"])
}

///|
test "rejected ignore names and malformed input cannot yield an empty match" {
  let ok = "id,n,x\nA,1,2"
  for
    entry in [
      (["id"], ok, "cannot ignore key"),
      (["n", "n"], ok, "duplicate ignored"),
      (["y"], ok, "before: missing ignored"),
      (["x"], "id,n\nA,1", "after: missing ignored"),
      (["x"], "id,n,x\nA,1", "expected 3 fields"),
    ] {
    let (ignore, fresh, why) = entry
    let _ = @rowcheck.compare(
      ok,
      fresh,
      key="id",
      options=@rowcheck.Options::new(ignore~),
    ) catch {
      @rowcheck.Invalid(e) => {
        assert_true(e.contains(why), msg=e)
        continue
      }
    }
    fail("expected a validation error")
  }
}
