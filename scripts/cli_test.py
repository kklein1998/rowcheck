"""Exercise the built Wasm command. Requires Python 3.9+ and moonrun on PATH."""
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "_build/wasm/debug/build/cmd/main/main.wasm"


def run(code, *args):
    p = subprocess.run(["moonrun", APP, "--", *args], capture_output=True, timeout=20)
    assert p.returncode == code, (args, code, p.returncode, p.stderr)
    if code == 2:
        assert not p.stdout and b"rowcheck:" in p.stderr, (p.stdout, p.stderr)
        return None
    assert not p.stderr, p.stderr
    return json.loads(p.stdout)


def main():
    if not __debug__:
        raise RuntimeError("Assertions must be enabled")
    with TemporaryDirectory(prefix="rowcheck-") as tmp:
        old = Path(tmp) / "old data.csv"
        new = Path(tmp) / "新表.csv"
        group = ("--key", "id")
        a = b'id,n\nA,1\nA,2\n'
        old.write_bytes(a)
        run(2, *group, old, new)
        for data, code, kind in [
            (b'n,id\r\n2,A\r\n1,A\r\n', 0, "unchanged"),
            (a + b'A,2\n', 1, "added"),
            (b'id,n\nA,2\n', 1, "removed"),
            (b'id,n\nA,2\nA,5\n', 1, "changed"),
            (b'id,n\nA,3\nA,4\n', 1, "conflicts"),
        ]:
            new.write_bytes(data)
            result = run(code, "--check", *group, old, new)
            assert result[kind] and result == run(0, *group, old, new)
            assert new.read_bytes() == data
        summary = run(1, *group, "--check", "--summary", old, new)
        assert summary["conflict_groups"] == 1 and "columns" not in summary
        review = run(1, "--review", "--check", *group, old, new)
        positions = [{"record": 1, "line": 2}, {"record": 2, "line": 3}]
        assert review == {"summary": summary, "groups": [
            {"group": 1, "before": positions, "after": positions}]}
        trace = run(1, "--trace", *group, "--check", old, new)
        assert not trace["matched"] and len(trace["report"]["conflicts"]) == 1
        for flags in [(), ("--check", "--check", *group), ("--unknown",),
                      (*group, "--summary", "--trace"), (*group, "--review", "--trace"),
                       (*group, "--rename-after", "x")]:
            run(2, *flags, old, new)
        for data in [b'id,n\n', b'id,n\nA,\xff\n', b'id,n\nA,"open\n', b'id,n\nA\n']:
            new.write_bytes(data)
            if data == b'id,n\n':
                assert len(run(1, "--check", *group, old, new)["removed"]) == 2
            else:
                run(2, "--check", *group, old, new)
            assert new.read_bytes() == data
        new.write_bytes(b'no\tqty\nA\t2\nA\t1\n')
        result = run(0, *group, "--check", "--after-sep", "tab",
                     "--rename-after", "no", "id", "--rename-after", "qty", "n", old, new)
        assert result["unchanged"] == 2
        assert old.read_bytes() == a
    print("CLI exit codes, output channels, validation and source preservation OK")


if __name__ == "__main__":
    main()
