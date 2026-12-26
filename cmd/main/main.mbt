///|
let usage = "Usage: rowcheck --key COLUMN [--key COLUMN ...] BEFORE.csv AFTER.csv"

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
  let keys = []
  let mut i = 1
  while i + 1 < args.length() && args[i] == "--key" {
    keys.push(args[i + 1])
    i += 2
  }
  guard !keys.is_empty() && args.length() == i + 2 else { return stop(usage) }
  let a = read(args[i])
  let b = read(args[i + 1])
  let report : Json = try {
    match keys {
      [key] => Json(@rowcheck.compare(a, b, key~))
      _ => Json(@rowcheck.compare_keys(a, b, keys~))
    }
  } catch {
    @rowcheck.Invalid(message) => return stop(message)
  }
  println(report.stringify(indent=2))
}
