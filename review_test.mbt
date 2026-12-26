///|
test "pass positions to reviewers without forwarding supplier codes or amounts" {
  let a = "SecretId,SecretItem\nZ,\"x\ny\"\nSecretA,11\nSecretB,21\nSecretA,12\nSecretC,31"
  let b = "SecretId,SecretItem\nSecretB,23\nSecretB,24\nSecretA,14\nSecretC,32"
  let result = @rowcheck.compare(a, b, key="SecretId").review()
  assert_eq(result.groups.map(g => g.group), [1, 2])
  assert_eq(result.groups[0].before.map(p => [p.record, p.line]), [
    [2, 4],
    [4, 6],
  ])
  assert_eq(result.groups[0].after.map(p => p.line), [4])
  assert_eq(result.groups[1].before.map(p => p.line), [5])
  assert_eq(result.groups[1].after.map(p => p.line), [2, 3])
  assert_eq(result.summary.changed, 1)
  assert_eq(result.summary.removed, 1)
  let text = Json(result).stringify()
  for value in ["Secret", "11", "14", "21", "32", "cells", "key", "columns"] {
    assert_false(text.contains(value))
  }
}

///|
test "joint key differences without ambiguity do not enter the queue" {
  let r = @rowcheck.compare_keys("a,b,x\nX,Z,1", "a,b,x\nX,Z,2", keys=["a", "b"])
  assert_true(r.has_differences())
  let pending = r.review()
  assert_true(pending.groups.is_empty())
  assert_eq(pending.summary.changed, 1)
}
