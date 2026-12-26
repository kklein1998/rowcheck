///|
test "translate key and ignored header before comparing reordered exports" {
  let a = "id,n,at\n007,5,now"
  let b = "时间|数量|编号\nlater|7|007"
  let options = @rowcheck.Options::new(after_sep='|', ignore=["at"], rename_after=[
    ("编号", "id"),
    ("数量", "n"),
    ("时间", "at"),
  ])
  let r = @rowcheck.compare(a, b, key="id", options~)
  assert_eq(r.columns, ["id", "n"])
  assert_eq(r.changed[0].fields[0].column, "n")
  assert_eq(r.changed[0].fields[0].after, "7")
  assert_eq(r.changed[0].key, "007")
}

///|
test "simultaneous rename does not cascade" {
  let r = @rowcheck.compare_keys(
    "a,b,v\n1,2,x",
    "a,b,v\n2,1,x",
    keys=["a", "b"],
    options=@rowcheck.Options::new(rename_after=[("a", "b"), ("b", "a")]),
  )
  assert_eq(r.unchanged, 1)
}

///|
test "missing names and collisions fail before comparison" {
  for
    trial in [
      ("a,b", [("q", "a")], "missing rename source"),
      ("a,b", [("b", "a")], "duplicate header"),
      ("a,a", [("a", "b")], "duplicate header"),
      ("a,c", [("c", "b"), ("c", "d")], "repeated rename source"),
      ("a,c", [("c", " ")], "blank header"),
      ("a,c\n1,", [("c", "b")], "blank key"),
    ] {
    let (after, rename_after, why) = trial
    let _ = @rowcheck.compare(
      "a,b",
      after,
      key="b",
      options=@rowcheck.Options::new(rename_after~),
    ) catch {
      @rowcheck.Invalid(message) => {
        assert_true(message.contains(why), msg=message)
        continue
      }
    }
    fail("expected a header validation error")
  }
}
