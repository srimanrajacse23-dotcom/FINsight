"""CC BY 4.0 Online Retail II, D. Chen, DOI 10.24432/C5CG6D."""

from zipfile import ZipFile
from io import BytesIO
from collections import Counter
from datetime import date, timedelta
from decimal import Decimal
from xml.etree.ElementTree import iterparse, fromstring
import numpy as np
from experiments.r7.forecast import forecast
from experiments.shared.data import cfg, save, write
from generator.dataset import checksum
from generator.validation import check
from .data import DATA, OUT


def extract(path):
    z = ZipFile(BytesIO(ZipFile(path).read("online_retail_II.xlsx")))
    strings = [
        "".join(s.itertext()) for s in fromstring(z.read("xl/sharedStrings.xml"))
    ]
    total = Counter()
    counts = Counter()
    for i in [1, 2]:
        with z.open(f"xl/worksheets/sheet{i}.xml") as f:
            for _, row in iterparse(f):
                if not row.tag.endswith("}row"):
                    continue
                cells = {
                    c.get("r")[0]: c.findtext("{*}v")
                    for c in row
                    if c.get("r")[0] in "DEF"
                }
                first = row.get("r") == "1"
                row.clear()
                if first:
                    check(
                        [strings[int(cells[k])] for k in "DEF"]
                        == ["Quantity", "InvoiceDate", "Price"],
                        "columns",
                    )
                    continue
                counts["lines"] += 1
                day = date(1899, 12, 30) + timedelta(days=int(float(cells["E"])))
                q, price = int(cells["D"]), Decimal(cells["F"])
                if (i == 1 and day >= date(2010, 12, 1)) or day >= date(2011, 12, 1):
                    counts["overlap_or_partial"] += 1
                elif q <= 0 or price <= 0:
                    counts["nonpositive"] += 1
                else:
                    total[day.isoformat()[:7]] += int(round(q * price * 100))
                    counts["included"] += 1
    check(len(total) == 24 and counts["lines"] == 1067371, "unexpected source")
    return total, counts


def run():
    path = DATA / "uci.zip"
    total, counts = extract(path)
    months = sorted(total)
    a = np.array([[total[m] for m in months]])
    results = []
    for h in [1, 3, 6]:
        for t in range(20, 24):
            for k, v in forecast(a[:, : t - h + 1], np.array([0]), h, cfg(7)).items():
                if k != "profile":
                    results.append(
                        dict(
                            month=months[t],
                            lead=h,
                            model=k,
                            actual=a[0, t],
                            prediction=v[0],
                            error=abs(v[0] - a[0, t]),
                        )
                    )
    write(OUT / "external.csv", results)
    save(OUT / "external.json", dict(sha256=checksum(path), counts=counts, pence=total))


if __name__ == "__main__":
    run()
