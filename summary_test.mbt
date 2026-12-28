///|
test "summary accounts for asymmetric groups and counts fields separately" {
  let a = "name,v,qty\nP,one,1\nP,one,1\nP,two,3\nQ,old,2\nX,z,1\nX,z,1"
  let b = "v,name,qty\none,P,1\nthree,P,3\nnew,Q,3\nlast,Y,4"
  let s = @rowcheck.compare(a, b, key="name").summary()
  assert_eq(s.before_rows, 6)
  assert_eq(s.after_rows, 4)
  assert_eq(s.unchanged, 1)
  assert_eq(s.changed, 1)
  assert_eq(s.changed_fields, 2)
  assert_eq(s.added, 1)
  assert_eq(s.removed, 2)
  assert_eq(s.conflict_groups, 1)
  assert_eq(s.conflict_before, 2)
  assert_eq(s.conflict_after, 1)
}

///|
test "composite summary contains no header or value" {
  let a = "PrivateCol,Dept,qty\nPrivateKey,S,PrivateOld"
  let b = "PrivateCol,Dept,qty\nPrivateKey,S,PrivateNew"
  let s = @rowcheck.compare_keys(a, b, keys=["PrivateCol", "Dept"]).summary()
  assert_false(Json(s).stringify().contains("Private"))
  assert_eq(s.changed_fields, 1)
  assert_eq(s.conflict_groups, 0)
}

///|
test "empty exports and ignored changes reconcile to zero differences" {
  let s = @rowcheck.compare("a,b", "a,b\n", key="a").summary()
  assert_eq(s.before_rows + s.after_rows, 0)
  let t = @rowcheck.compare(
    "a,b\nk,x",
    "a,b\nk,y",
    key="a",
    options=@rowcheck.Options::new(ignore=["b"]),
  ).summary()
  assert_eq(t.before_rows, 1)
  assert_eq(t.unchanged, 1)
  assert_eq(t.changed_fields, 0)
}

///|
test "counting respects compound keys, renames, projections, dialects and quoted newlines" {
  let left = "shop,id,qty,note,run\r\nA,001,03,\"two\nlines\",1\r\nA,001,03,\"two\nlines\",2\r\nB,001,05,ok,3"
  let right = "desc|store|id|qty|run\n\"two\nlines\"|A|001|03|9\nok|B|001|5|4\nread|A|001|8|6"
  let options = @rowcheck.Options::new(after_sep='|', ignore=["run"], rename_after=[
    ("store", "shop"),
    ("desc", "note"),
  ])
  let keys = ["shop", "id"]
  let s = @rowcheck.summarize(left, right, keys~, options~)
  assert_eq(s.unchanged, 1)
  assert_eq(s.changed, 2)
  assert_eq(s.changed_fields, 3)
  assert_eq(s.conflict_groups, 0)
  assert_true(s.has_differences())
  let t = @rowcheck.compare_keys(left, right, keys~, options~).summary()
  assert_eq(Json(s).stringify(), Json(t).stringify())
}

///|
test "summary rejects malformed input even when the ignored column is last" {
  let options = @rowcheck.Options::new(ignore=["run"])
  for bad in ["id,v,run\nx,z", "id,v,run\n ,z,q", "id,v,run\nx,z,\"bad"] {
    let ok = try {
      ignore(@rowcheck.summarize("id,v,run", bad, keys=["id"], options~))
      false
    } catch {
      @rowcheck.Invalid(_) => true
    }
    assert_true(ok)
  }
}
