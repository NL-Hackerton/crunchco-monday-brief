/// Supplier delivery statistics computed with Embedded Python: lead time,
/// lateness distribution and recent trend per supplier, used to rank which
/// supplier Sam should call first.
Class CrunchCo.Analytics.SupplierStats
{

/// Returns a JSON array (string) of supplier statistics, worst first.
ClassMethod Compute(asOf As %String = "") As %String [ Language = python ]
{
import iris, json, statistics
from datetime import date, datetime

if not asOf:
    asOf = iris.cls("CrunchCo.Config").Get("asOf")
as_of = date.fromisoformat(asOf)

def day(ts):
    return datetime.strptime(str(ts)[:10], "%Y-%m-%d").date() if ts else None

rows = iris.sql.exec(
    "SELECT s.supplierId, p.name, s.actualShipDate, s.actualTimeOfArrival, "
    "s.estimatedTimeOfArrival, s.committedTimeOfArrival, s.requestedTimeOfArrival "
    "FROM SC_Data.SupplyShipment s LEFT JOIN SC_Data.Supplier p ON p.uid = s.supplierId")
stats = {}
for sid, name, shipped, actual, eta, committed, requested in rows:
    s = stats.setdefault(sid, {"supplierId": sid, "name": name or sid, "delivered": 0, "late": 0,
                               "daysLate": [], "lead": [], "recent": [], "atRisk": 0, "inTransit": 0})
    promise = day(committed) or day(requested)
    if actual:
        a = day(actual)
        s["delivered"] += 1
        if promise:
            d = (a - promise).days
            s["daysLate"].append(d)
            if d > 0:
                s["late"] += 1
            if (as_of - a).days <= 14:
                s["recent"].append(1 if d > 0 else 0)
        if shipped:
            s["lead"].append((a - day(shipped)).days)
    else:
        s["inTransit"] += 1
        if promise and eta and day(eta) > promise:
            s["atRisk"] += 1

out = []
for s in stats.values():
    late = s["daysLate"]
    lead = sorted(s["lead"])
    n = s["delivered"]
    on_time = round(100.0 * (n - s["late"]) / n, 1) if n else None
    recent_late = round(100.0 * sum(s["recent"]) / len(s["recent"]), 1) if s["recent"] else None
    late_only = [d for d in late if d > 0]
    out.append({
        "supplierId": s["supplierId"], "name": s["name"],
        "delivered": n, "late": s["late"], "onTimePct": on_time,
        "recentLatePct": recent_late,
        "avgDaysLateWhenLate": round(statistics.mean(late_only), 1) if late_only else 0,
        "worstDaysLate": max(late) if late else 0,
        "leadTimeMedian": statistics.median(lead) if lead else None,
        "leadTimeP90": lead[int(0.9 * (len(lead) - 1))] if lead else None,
        "inTransit": s["inTransit"], "inTransitAtRisk": s["atRisk"],
    })
# call first: most shipments at risk now, then the worst recent record
out.sort(key=lambda r: (-r["inTransitAtRisk"], -(r["recentLatePct"] or 0), r["onTimePct"] or 0))
return json.dumps(out)
}

/// Rewrite the contest BOM file into the header and boolean format that the SCO
/// loader (SC.Core.Util.DataLoader.LoadBOM) accepts. Returns the row count.
ClassMethod PrepareBOM(source As %String, target As %String) As %Integer [ Language = python ]
{
import csv
mapping = {"bomid": "bomid", "ProductId": "ProductId", "ItemId": "ItemId", "Parent Item Id": "ParentItemId",
           "Quantity": "Quantity", "Unit of Measure": "UnitofMeasure", "Is Alternate": "IsAlternate",
           "SubstituteFor": "SubstituteFor"}
yes = {"YES": "1", "Y": "1", "TRUE": "1", "1": "1"}
count = 0
with open(source, newline="") as fin, open(target, "w", newline="") as fout:
    reader = csv.DictReader(fin)
    fields = [mapping.get(h, h.replace(" ", "")) for h in reader.fieldnames]
    writer = csv.DictWriter(fout, fieldnames=fields)
    writer.writeheader()
    for row in reader:
        out = {mapping.get(k, k.replace(" ", "")): v for k, v in row.items()}
        out["IsAlternate"] = yes.get((out.get("IsAlternate") or "").strip().upper(), "0")
        writer.writerow(out)
        count += 1
return count
}

}
