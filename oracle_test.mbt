///|
/// Independent, deliberately slow reference. Remove the first literal match
/// from a list, then classify the remaining occurrences one key at a time.
fn positions(
  a : Array[String],
  b : Array[String],
) -> (Array[String], Array[String], Array[String]) {
  let left = Array::make(a.length(), "")
  let right = Array::make(b.length(), "")
  let paired = []
  for i, value in a {
    for j, candidate in b {
      if right[j] == "" && candidate == value {
        left[i] = "same"
        right[j] = "same"
        paired.push("\{i + 1}/\{j + 1}")
        break
      }
    }
  }
  for key in ["A", "B"] {
    let old = []
    let fresh = []
    for i, entry in a {
      if left[i] == "" && entry.has_prefix(key) {
        old.push(i)
      }
    }
    for j, entry in b {
      if right[j] == "" && entry.has_prefix(key) {
        fresh.push(j)
      }
    }
    let tag = if old.is_empty() || fresh.is_empty() {
      "single"
    } else if old.length() == 1 && fresh.length() == 1 {
      "change"
    } else {
      "open"
    }
    for i in old {
      left[i] = tag
    }
    for j in fresh {
      right[j] = tag
    }
  }
  (left, right, paired)
}

///|
fn tables(max_rows : Int32) -> Array[Array[String]] {
  let all : Array[Array[String]] = [[]]
  let mut level : Array[Array[String]] = [[]]
  for i = 0; i < max_rows; i = i + 1 {
    let next = []
    for prefix in level {
      for item in ["A,0", "A,1", "B,0", "B,2"] {
        let row = prefix.copy()
        row.push(item)
        next.push(row)
        all.push(row)
      }
    }
    level = next
  }
  all
}

///|
test "every position is classified exactly once across 7225 pairs of exports" {
  let inputs = tables(3)
  assert_eq(inputs.length(), 85)
  for a in inputs {
    for b in inputs {
      let old = "id,v\n" + a.join("\n")
      let fresh = "id,v\n" + b.join("\n")
      let trace = @rowcheck.audit(old, fresh, keys=["id"])
      let r = trace.report
      let (want_left, want_right, want_matches) = positions(a, b)
      let left = Array::make(a.length(), "")
      let right = Array::make(b.length(), "")
      // Concatenation also detects accidental double classification.
      for m in trace.matched {
        left[m.before.record - 1] += "same"
        right[m.after.record - 1] += "same"
      }
      for m in r.removed {
        left[m.at.record - 1] += "single"
      }
      for m in r.added {
        right[m.at.record - 1] += "single"
      }
      for m in r.changed {
        left[m.before.record - 1] += "change"
        right[m.after.record - 1] += "change"
        assert_eq(m.fields.length(), 1)
        assert_eq(m.fields[0].column, "v")
        assert_eq(m.key[0] + "," + m.fields[0].before, a[m.before.record - 1])
        assert_eq(m.key[0] + "," + m.fields[0].after, b[m.after.record - 1])
      }
      for c in r.conflicts {
        for m in c.before {
          assert_eq(c.key[0], m.cells[0])
          left[m.at.record - 1] += "open"
        }
        for m in c.after {
          assert_eq(c.key[0], m.cells[0])
          right[m.at.record - 1] += "open"
        }
      }
      let pairs = trace.matched.map(m => "\{m.before.record}/\{m.after.record}")
      assert_eq(pairs, want_matches)
      assert_eq(left, want_left)
      assert_eq(right, want_right)
      let s = r.summary()
      let counts = @rowcheck.summarize(old, fresh, keys=["id"])
      assert_eq(Json(counts).stringify(), Json(s).stringify())
      assert_eq(counts.has_differences(), r.has_differences())
      assert_eq(s.unchanged, want_matches.length())
      assert_eq(s.before_rows, a.length())
      assert_eq(s.after_rows, b.length())
    }
  }
}
