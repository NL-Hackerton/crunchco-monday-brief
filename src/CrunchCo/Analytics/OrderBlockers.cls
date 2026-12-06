/// Which late store orders can be packed today, and which wait for a component.
/// Explodes every late order through the bill of materials (SC.Data.BOM),
/// allocates shippable stock (lots with at least minShelfDays of life left on
/// asOf) to the oldest commitments first, and for each shortage points at the
/// next inbound supply shipment that carries the missing part. This ties the
/// three contest problems together: late suppliers and expiring stock are what
/// keep a store order from shipping.
Class CrunchCo.Analytics.OrderBlockers
{

/// JSON: {lateOrders, packable, blocked, shortages[], packNow[], waiting[]}
ClassMethod Compute(asOf As %String = "", minDays As %Integer = "") As %String [ Language = python ]
{
import iris, json
from collections import Counter, defaultdict
from datetime import date

cfg = iris.cls("CrunchCo.Config")
if not asOf:
    asOf = cfg.Get("asOf")
if minDays == "" or minDays is None:
    minDays = int(cfg.Get("minShelfDays"))
as_of = date.fromisoformat(asOf)
site = cfg.Warehouse()

def day(ts):
    return date.fromisoformat(str(ts)[:10]) if ts else None

names = {uid: name for uid, name in iris.sql.exec("SELECT uid, name FROM SC_Data.Product")}
stores = {uid: name for uid, name in iris.sql.exec("SELECT uid, name FROM SC_Data.Customer")}
suppliers = {uid: name for uid, name in iris.sql.exec("SELECT uid, name FROM SC_Data.Supplier")}

bom = defaultdict(list)
for product, item, qty in iris.sql.exec("SELECT productId, itemId, quantity FROM SC_Data.BOM"):
    bom[product].append((item, float(qty or 0)))

available = Counter()
for item, qty, exp in iris.sql.exec(
        "SELECT productId, quantity, expirationDate FROM SC_Data.ProductInventory WHERE siteLocationId = ? AND quantity > 0", site):
    d = day(exp)
    if d is None or (d - as_of).days >= minDays:
        available[item] += float(qty)
stock_start = dict(available)

lines = defaultdict(list)
for order, product, qty in iris.sql.exec("SELECT salesOrderId, productId, quantity FROM SC_Data.SalesOrderLine"):
    lines[order].append((product, float(qty or 0)))

late = []
for uid, customer, status, committed, requested, value in iris.sql.exec(
        "SELECT uid, customerId, orderStatus, committedShipDate, requestedShipDate, orderValue FROM SC_Data.SalesOrder"):
    state = iris.cls("CrunchCo.Cube.Fn").SalesOrderState(status, committed, requested)
    if state == "LateToShip":
        late.append((str(committed or requested), uid, customer, float(value or 0)))
late.sort()

inbound = defaultdict(list)
for sid, supplier, eta, committed, item, qty in iris.sql.exec(
        "SELECT s.uid, s.supplierId, s.estimatedTimeOfArrival, s.committedTimeOfArrival, l.productId, l.quantityShipped "
        "FROM SC_Data.SupplyShipment s JOIN SC_Data.SupplyShipmentLine l ON l.supplyShipmentId = s.uid "
        "WHERE s.actualTimeOfArrival IS NULL ORDER BY s.estimatedTimeOfArrival"):
    inbound[item].append({"shipmentId": sid, "supplier": suppliers.get(supplier, supplier),
                          "eta": str(eta)[:10] if eta else None, "committed": str(committed)[:10] if committed else None,
                          "quantity": float(qty or 0)})

pack_now, waiting = [], []
short_orders = Counter()
short_qty = Counter()
for committed, uid, customer, value in late:
    need = Counter()
    for product, qty in lines[uid]:
        for item, per in bom.get(product, []):
            need[item] += qty * per
    missing = {item: q - available[item] for item, q in need.items() if available[item] < q}
    entry = {"orderId": uid, "store": stores.get(customer, customer), "committedShip": committed[:10], "value": round(value, 2)}
    if not missing:
        for item, q in need.items():
            available[item] -= q
        pack_now.append(entry)
    else:
        entry["missing"] = [{"item": i, "itemName": names.get(i, i), "short": round(q, 1),
                             "nextInbound": (inbound.get(i) or [None])[0]} for i, q in sorted(missing.items())]
        waiting.append(entry)
        for i, q in missing.items():
            short_orders[i] += 1
            short_qty[i] += q

shortages = [{"item": i, "itemName": names.get(i, i), "orders": n, "shortQuantity": round(short_qty[i], 1),
              "shippableStock": stock_start.get(i, 0), "inbound": inbound.get(i, [])[:3]}
             for i, n in short_orders.most_common()]
return json.dumps({"asOf": asOf, "minDays": int(minDays), "lateOrders": len(late), "packable": len(pack_now),
                   "blocked": len(waiting), "shortages": shortages, "packNow": pack_now[:25], "waiting": waiting[:25]})
}

}
