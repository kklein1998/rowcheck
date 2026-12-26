///|
let usage = "Usage: rowcheck --key COLUMN BEFORE.csv AFTER.csv"

///|
fn[T] stop(message : String) -> T {
  eprintln("rowcheck: \{message}")
  @env.exit(2)
}

///|
async fn read(path : String) -> String {
  let data = @fs.read_binary(path) catch {
    e => stop("cannot read \{Json(path).stringify()}: \{e}")
  }
  @utf8.decode(data[:]) catch {
    _ => stop("invalid UTF-8 in \{Json(path).stringify()}")
  }
}

///|
async fn main {
  let args = @env.args()
  if args is [_, "--help"] {
    println(usage)
    return
  }
  guard args is [_, "--key", key, before, after] else { return stop(usage) }
  let a = read(before)
  let b = read(after)
  let report = @rowcheck.compare(a, b, key~) catch {
    @rowcheck.Invalid(message) => return stop(message)
  }
  println(Json(report).stringify(indent=2))
}
