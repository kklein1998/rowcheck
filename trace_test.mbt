///|
test "trace crosses sorted input and pairs earliest duplicate copies" {
  let a = "id,v\nA,\"x\ny\"\nB,z\nA,\"x\ny\"\nA,\"x\ny\""
  let b = "v,id\nz,B\n\"x\ny\",A\nq,A\n\"x\ny\",A"
  let t = @rowcheck.audit(a, b, keys=["id"])
  assert_eq(t.matched.map(p => [p.before.record, p.after.record]), [
    [1, 2],
    [2, 1],
    [3, 4],
  ])
  assert_eq(t.matched.map(p => [p.before.line, p.after.line]), [
    [2, 3],
    [4, 2],
    [5, 6],
  ])
  assert_eq(t.report.changed[0].before.line, 7)
  assert_eq(t.report.changed[0].after.line, 5)
  assert_eq(t.report.unchanged, t.matched.length())
  assert_eq(
    Json(t.report).stringify(),
    Json(@rowcheck.compare_keys(a, b, keys=["id"])).stringify(),
  )
}

///|
test "earliest new copy wins, remaining rows retain input locations" {
  let a = "shop,id,v,time\nA,2,foo,t"
  let b = "shop,id,v,time\nA,2,foo,u\nB,2,foo,v\nA,2,foo,w"
  let t = @rowcheck.audit(
    a,
    b,
    keys=["shop", "id"],
    options=@rowcheck.Options::new(ignore=["time"]),
  )
  assert_eq(t.matched.map(m => m.after.record), [1])
  assert_eq(t.report.added.map(r => r.at.record), [2, 3])
  assert_false(Json(t.matched).stringify().contains("foo"))
}

///|
test "no automatic pairing of ambiguous residuals or empty inputs" {
  let t = @rowcheck.audit("k,x\nA,1\nA,2", "k,x\nA,3", keys=["k"])
  assert_true(t.matched.is_empty())
  assert_eq(t.report.conflicts.length(), 1)
  let empty = @rowcheck.audit("k", "k", keys=["k"])
  assert_true(empty.matched.is_empty())
  assert_eq(empty.report.unchanged, 0)
}
