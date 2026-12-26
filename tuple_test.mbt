///|
test "store plus order isolates one store's duplicate details from another store" {
  let old = "store,id,item,qty\n甲,001,茶,1\n乙,001,茶,3\n甲,001,纸,2"
  let new = "id,item,qty,store\n001,纸,4,甲\n001,茶,1,甲\n001,茶,7,乙"
  let r = @rowcheck.compare_keys(old, new, keys=["store", "id"])
  assert_eq(r.key_column, ["store", "id"])
  assert_eq(r.unchanged, 1)
  assert_eq(r.changed.map(c => c.key), [["乙", "001"], ["甲", "001"]])
  assert_eq(r.changed.map(c => c.fields[0].after), ["7", "4"])
  assert_true(r.conflicts.is_empty())
  assert_eq(@rowcheck.compare(old, new, key="id").conflicts.length(), 1)
}

///|
test "tuple boundaries are not string delimiters and the key order is explicit" {
  let a = "s,id,n\nx|y,z,1\nx,y|z,2\nS,01,0\nS,01,0"
  let b = "s,id,n\nx,y|z,3\nx|y,z,4\nS,01,8"
  let r = @rowcheck.compare_keys(a, b, keys=["id", "s"])
  assert_eq(r.changed.map(c => c.key), [["z", "x|y"], ["y|z", "x"]])
  assert_eq(r.changed.map(c => c.fields[0].after), ["4", "3"])
  assert_eq(r.conflicts[0].key, ["01", "S"])
  assert_eq(r.conflicts[0].before.length(), 2)
}

///|
test "all key components are required in each file and each record" {
  let ok = "s,id,n\nA,K,1"
  for
    pair in [
      ([], "at least one"),
      (["s", "s"], "duplicate key"),
      (["s", "q"], "missing key"),
    ] {
    let (keys, reason) = pair
    let _ = @rowcheck.compare_keys(ok, ok, keys~) catch {
      @rowcheck.Invalid(m) => {
        assert_true(m.contains(reason), msg=m)
        continue
      }
    }
    fail("accepted bad key configuration")
  }
  let _ = @rowcheck.compare_keys(ok, "n,id,s\n1, ,A", keys=["s", "id"]) catch {
    @rowcheck.Invalid(m) => {
      assert_true(m.contains("after line 2: blank key"), msg=m)
      return
    }
  }
  fail("accepted a blank second component")
}
