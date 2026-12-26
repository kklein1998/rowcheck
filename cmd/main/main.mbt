///|
let usage = "Usage: rowcheck [--summary | --trace] --key COLUMN [--key COLUMN ...] [--ignore COLUMN ...] [--before-sep SEP] [--after-sep SEP] BEFORE AFTER\nSEP: comma, tab, semicolon or pipe"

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
fn separator(name : String) -> Char {
  match name {
    "comma" => ','
    "tab" => '\t'
    "semicolon" => ';'
    "pipe" => '|'
    _ => stop("expected comma, tab, semicolon or pipe as delimiter")
  }
}

///|
async fn main {
  let args = @env.args()
  if args is [_, "--help"] {
    println(usage)
    return
  }
  let mut summary = false
  let mut trace = false
  let keys = []
  let ignore = []
  let mut i = 1
  let mut left : Char? = None
  let mut right : Char? = None
  while i + 2 < args.length() {
    if args[i] == "--summary" || args[i] == "--trace" {
      if summary || trace {
        return stop(usage)
      }
      summary = args[i] == "--summary"
      trace = !summary
      i += 1
      continue
    }
    match args[i] {
      "--key" => keys.push(args[i + 1])
      "--ignore" => ignore.push(args[i + 1])
      "--before-sep" if left is None => left = Some(separator(args[i + 1]))
      "--after-sep" if right is None => right = Some(separator(args[i + 1]))
      _ => return stop(usage)
    }
    i += 2
  }
  guard !keys.is_empty() && args.length() == i + 2 else { return stop(usage) }
  let options = @rowcheck.Options::new(
    before_sep=left.unwrap_or(','),
    after_sep=right.unwrap_or(','),
    ignore~,
  )
  let a = read(args[i])
  let b = read(args[i + 1])
  let report : Json = try {
    match keys {
      _ if trace => Json(@rowcheck.audit(a, b, keys~, options~))
      [key] => {
        let r = @rowcheck.compare(a, b, key~, options~)
        if summary {
          Json(r.summary())
        } else {
          Json(r)
        }
      }
      _ => {
        let r = @rowcheck.compare_keys(a, b, keys~, options~)
        if summary {
          Json(r.summary())
        } else {
          Json(r)
        }
      }
    }
  } catch {
    @rowcheck.Invalid(message) => return stop(message)
  }
  println(report.stringify(indent=2))
}
