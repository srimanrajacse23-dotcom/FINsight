"""Read-only inventory and arithmetic reconstruction."""

import csv
import hashlib
import subprocess
from pathlib import Path
from statistics import mean
from experiments.shared.data import write

D = Path("paper/r10/tables")
E = Path("exports/r10")


def inventory():
    for p in sorted(Path("exports").rglob("*")):
        if p.is_file() and E not in p.parents:
            with p.open("rb") as f:
                head = f.readline(250)
                f.seek(0)
                digest = hashlib.file_digest(f, "sha256").hexdigest()
            yield dict(
                path=str(p),
                size=p.stat().st_size,
                sha256=digest,
                schema=head.decode(errors="replace").strip()
                if p.suffix == ".csv"
                else "",
            )


def sources():
    for name in subprocess.check_output(
        ["git", "ls-tree", "-r", "--name-only", "38aa285", "."], text=True
    ).splitlines():
        p = Path(name)
        data = p.read_bytes()
        lines = data.decode(errors="replace").splitlines()
        yield dict(
            path=name,
            lines=len(lines),
            sha256=hashlib.sha256(data).hexdigest(),
            sections=" | ".join(
                s[:80]
                for s in lines
                if s.startswith(("# ", "## ", "def ", "class ", "\\section"))
            ),
        )


def f1(rows):
    tp, fp, fn = [sum(int(r[k]) for r in rows) for k in ["tp", "fp", "fn"]]
    return 2 * tp / (2 * tp + fp + fn)


def audit():
    allrows = []
    out = []
    original = sorted(Path("exports/r9_results/detection").glob("*/100"))
    for d in original or [Path(str(i)) / "100" for i in range(20270131, 20270136)]:

        def read(name):
            if not original:
                with (D / "r9_counts.csv").open() as f:
                    return [
                        r
                        for r in csv.DictReader(f)
                        if r["seed"] == d.parent.name and r["source"] == name
                    ]
            with (d / (name + ".csv")).open() as f:
                return [r for r in csv.DictReader(f) if r["model"] == "r6"]

        rows = read("profiles")
        assert (
            len(rows) == 4 and abs(f1(rows) - float(read("metrics")[0]["f1"])) < 1e-12
        )
        allrows.extend(rows)
        out.append(
            dict(
                seed=d.parent.name,
                **{r["profile"]: f1([r]) for r in rows},
                population=f1(rows),
            )
        )
    assert len(out) == 5
    write(D / "arithmetic.csv", out)
    print({k: mean(r[k] for r in out) for k in out[0] if k != "seed"})
    print("macro", mean(f1([r]) for r in allrows), "micro", f1(allrows))
    for w in ["n", "positive"]:
        print(
            w,
            sum(int(r[w]) * f1([r]) for r in allrows) / sum(int(r[w]) for r in allrows),
        )


if __name__ == "__main__":
    E.mkdir(exist_ok=True, parents=True)
    audit()
    write(D / "baseline.csv", sources())
    write(E / "history.csv", inventory())
