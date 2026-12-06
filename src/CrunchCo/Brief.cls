/// The Monday Morning Brief: everything Sam needs to decide, on one JSON document.
Class CrunchCo.Brief
{

ClassMethod Build(asOf As %String = "") As %DynamicObject
{
	set:asOf="" asOf = ##class(CrunchCo.Config).Get("asOf")
	set brief = {"asOf":(asOf), "warehouse":(##class(CrunchCo.Config).#WAREHOUSE), "generatedAt":($zdatetime($horolog, 3))}
	set brief.kpis = []
	for name="CrunchCoSupplierOnTime","CrunchCoInboundAtRisk","CrunchCoExpiringInventoryPct","CrunchCoLotsTooSoonToShip","CrunchCoLateSalesOrders","CrunchCoHumidityPeak72h" {
		do brief.kpis.%Push(##class(CrunchCo.KPI).Eval(name))
	}
	set brief.suppliers = ..Suppliers(asOf)
	set brief.lots = ..Lots(asOf)
	set brief.humidity = ..Humidity()
	set brief.sales = ..Sales()
	set brief.issues = ..OpenIssues()
	set brief.decisions = ..Decisions(brief)
	set brief.callFirst = $select($isobject(brief.decisions.%Get(0)):$piece($piece(brief.decisions.%Get(0).headline, "Call ", 2), " first", 1), 1:"")
	quit brief
}

/// Supplier ranking (Embedded Python statistics + SCO KPI) and the shipments to chase.
ClassMethod Suppliers(asOf As %String) As %DynamicObject
{
	set ranking = ##class(%DynamicAbstractObject).%FromJSON(##class(CrunchCo.Analytics.SupplierStats).Compute(asOf))
	set kpi = ##class(CrunchCo.KPI).Eval("CrunchCoSupplierOnTime", "supplier")
	set atRisk = []
	set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT s.uid, s.supplierId, p.name, s.committedTimeOfArrival, s.estimatedTimeOfArrival, s.actualShipDate FROM SC_Data.SupplyShipment s LEFT JOIN SC_Data.Supplier p ON p.uid = s.supplierId WHERE s.actualTimeOfArrival IS NULL ORDER BY s.committedTimeOfArrival")
	while rs.%Next() {
		set outcome = ##class(CrunchCo.Cube.Fn).DeliveryOutcome("SHIPPED", rs.committedTimeOfArrival, "", "", rs.estimatedTimeOfArrival)
		continue:outcome'="InTransitLate"
		do atRisk.%Push({"shipmentId":(rs.uid), "supplierId":(rs.supplierId), "supplier":(rs.name), "committed":($piece(rs.committedTimeOfArrival, " ")), "eta":($piece(rs.estimatedTimeOfArrival, " ")), "daysLate":(##class(CrunchCo.Cube.Fn).DaysLate(rs.committedTimeOfArrival, "", "", rs.estimatedTimeOfArrival)), "items":(..ShipmentItems(rs.uid)), "issueUid":(..OpenIssueFor("CrunchCoInboundAtRisk", rs.uid))})
	}
	quit {"ranking":(ranking), "onTimeKpi":(kpi), "atRisk":(atRisk)}
}

/// uid of the open SCO issue a KPI raised for a record, or "".
ClassMethod OpenIssueFor(kpi As %String, recordId As %String) As %String
{
	set uid = ""
	&sql(SELECT TOP 1 uid INTO :uid FROM SC_Data.Issue WHERE triggerObjectId = :kpi AND impactedObjectId = :recordId AND status = 'open')
	quit $select(SQLCODE=0:uid, 1:"")
}

ClassMethod ShipmentItems(shipmentId As %String) As %String
{
	set items = ""
	set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT l.productId, l.quantityShipped FROM SC_Data.SupplyShipmentLine l WHERE l.supplyShipmentId = ?", shipmentId)
	while rs.%Next() {
		set items = items_$select(items="":"", 1:", ")_##class(CrunchCo.Cube.Fn).ProductName(rs.productId)_" x"_(+rs.quantityShipped)
	}
	quit items
}

/// Pick list (next lot per item) and the stock that can no longer ship.
ClassMethod Lots(asOf As %String) As %DynamicObject
{
	set picks = ##class(CrunchCo.Lots).PickList(asOf)
	set blocked = [], blockedQty = 0
	set iter = picks.%GetIterator()
	while iter.%GetNext(, .p) {
		set qty = 0, n = 0, expired = 0
		set it = p.skipped.%GetIterator()
		while it.%GetNext(, .s) { set qty = qty + s.quantity, n = n + 1, expired = expired + (s.reason = "expired") }
		if n {
			do blocked.%Push({"item":(p.item), "itemName":(p.itemName), "lots":(n), "expiredLots":(expired), "quantity":(qty)})
			set blockedQty = blockedQty + qty
		}
	}
	quit {"picks":(picks), "blocked":(blocked), "blockedQuantity":(blockedQty), "risk":(..RiskLots(asOf))}
}

/// Humidity-exposed shippable lots of sensitive items, ordered so the ones with
/// the least life left go first: risk = sensitivity x (1 / days of shelf life left).
ClassMethod RiskLots(asOf As %String) As %DynamicArray
{
	set out = [], min = ##class(CrunchCo.Config).Get("minShelfDays")
	set peak = ##class(CrunchCo.Humidity.Alerts).PeakNext72h()
	set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT i.uid, i.productId, p.name, p.productFamily, i.quantity, i.expirationDate FROM SC_Data.ProductInventory i JOIN SC_Data.Product p ON p.uid = i.productId WHERE i.siteLocationId = ? AND i.quantity > 0 AND i.expirationDate IS NOT NULL ORDER BY i.expirationDate", ##class(CrunchCo.Config).#WAREHOUSE)
	while rs.%Next() {
		continue:'##class(CrunchCo.Config).IsSensitiveFamily(rs.productFamily)
		set days = ##class(CrunchCo.Config).DaysFromAsOf(rs.expirationDate)
		continue:days<min
		set score = $fnumber((+peak / 100) * (100 / (days + 1)), "", 2)
		do out.%Push({"lotId":(rs.uid), "item":(rs.productId), "itemName":(rs.name), "family":(rs.productFamily), "quantity":(+rs.quantity), "expirationDate":($piece(rs.expirationDate, " ")), "daysLeft":(days), "riskScore":(+score)})
		quit:out.%Size()>=8
	}
	quit out
}

ClassMethod Humidity() As %DynamicObject
{
	set loc = ##class(CrunchCo.Config).#WAREHOUSE
	do ##class(CrunchCo.Humidity.Alerts).Thresholds(.watch, .warn)
	set out = {"peak":(##class(CrunchCo.Humidity.Alerts).PeakNext72h()), "watch":(watch), "warn":(warn), "series":[], "issue":null, "zones":[]}
	set from = ##class(CrunchCo.Config).Get("asOf")_" 00:00:00"
	set until = $zdate(##class(CrunchCo.Config).AsOfH() + 3, 3)_" 00:00:00"
	set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT observedAt, relativeHumidity, source FROM CrunchCo_Data.WeatherReading WHERE locationId = ? AND observedAt >= ? AND observedAt < ? ORDER BY observedAt", loc, from, until)
	while rs.%Next() {
		do out.series.%Push({"t":(rs.observedAt), "rh":(+rs.relativeHumidity)})
		set out.source = rs.source
	}
	set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 uid, description, severity, status, issueData FROM SC_Data.Issue WHERE triggerObjectId = 'CrunchCoHumidityPeak72h' AND status = 'open' ORDER BY ID DESC")
	if rs.%Next() {
		set data = $select(rs.issueData'="":##class(%DynamicAbstractObject).%FromJSON(rs.issueData), 1:{})
		set out.issue = {"uid":(rs.uid), "description":(rs.description), "severity":(rs.severity), "data":(data)}
		set out.zones = ##class(CrunchCo.Humidity.Alerts).ZonePeaks(data.from, data.to)
	}
	quit out
}

ClassMethod Sales() As %DynamicObject
{
	set late = ##class(CrunchCo.KPI).Eval("CrunchCoLateSalesOrders", "store")
	set revenue = ##class(CrunchCo.KPI).Eval("CrunchCoRevenueByProduct", "product")
	set orders = ##class(%DynamicAbstractObject).%FromJSON(##class(CrunchCo.Analytics.OrderBlockers).Compute())
	quit {"lateByStore":(late.rows), "revenueByProduct":(revenue.rows), "lateOrders":(orders)}
}

ClassMethod OpenIssues() As %DynamicArray
{
	set out = []
	set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %EXACT(triggerObjectId) AS kpi, COUNT(*) AS n, MAX(severity) AS sev FROM SC_Data.Issue WHERE status = 'open' GROUP BY %EXACT(triggerObjectId) ORDER BY COUNT(*) DESC")
	while rs.%Next() {
		set def = ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiDefinitionByName(rs.kpi)
		do out.%Push({"kpi":(rs.kpi), "label":($select($isobject(def):def.label, 1:rs.kpi)), "open":(+rs.n), "maxSeverity":(+rs.sev)})
	}
	quit out
}

/// Three plain-language decisions for the top of the screen.
ClassMethod Decisions(brief As %DynamicObject) As %DynamicArray
{
	set out = []
	// call first: the supplier whose shipment blocks the most late store orders,
	// otherwise the one with the most late shipments on the road
	set top = brief.suppliers.ranking.%Get(0), blocker = ""
	set short = brief.sales.lateOrders.shortages.%Get(0)
	if $isobject(short) && $isobject(short.inbound.%Get(0)) {
		set blocker = short.inbound.%Get(0)
		set iter = brief.suppliers.ranking.%GetIterator()
		while iter.%GetNext(, .r) { set:r.name=blocker.supplier top = r }
	}
	if $isobject(blocker) {
		do out.%Push({"area":"suppliers", "headline":("Call "_blocker.supplier_" first"), "detail":("Shipment "_$extract(blocker.shipmentId, 1, 8)_" carries "_short.itemName_" and "_brief.sales.lateOrders.blocked_" late store order(s) wait for it. Its ETA "_$select(blocker.eta]brief.asOf:"is "_blocker.eta, 1:"was "_blocker.eta_" and it has not arrived")_" (committed "_blocker.committed_"). On-time rate "_top.onTimePct_"%, late rate in the last 14 days "_top.recentLatePct_"%.")})
	} elseif $isobject(top) {
		set ask = "", iter = brief.suppliers.atRisk.%GetIterator()
		while (ask = "") && iter.%GetNext(, .a) {
			set:a.supplierId=top.supplierId ask = " Start with shipment "_$extract(a.shipmentId, 1, 8)_" ("_a.items_"), committed "_a.committed_", ETA "_a.eta_"."
		}
		do out.%Push({"area":"suppliers", "headline":("Call "_top.name_" first"), "detail":(top.inTransitAtRisk_" shipment(s) on the road are past their committed day; on-time rate "_top.onTimePct_"%, late rate in the last 14 days "_top.recentLatePct_"%."_ask)})
	}
	set picks = brief.lots.picks, soonest = ""
	set iter = picks.%GetIterator()
	while iter.%GetNext(, .p) {
		continue:'$isobject(p.lot)
		if (soonest = "") || (p.lot.daysLeft < soonest.lot.daysLeft) { set soonest = p }
	}
	if $isobject(soonest) {
		do out.%Push({"area":"stock", "headline":("Pack "_soonest.itemName_" lot "_$extract(soonest.lot.lotId, 1, 8)_" first"), "detail":("It is the shippable lot with the least life left ("_soonest.lot.daysLeft_" days). "_brief.lots.blockedQuantity_" units across "_brief.lots.blocked.%Size()_" items can no longer ship and need a markdown or write-off decision.")})
	}
	set orders = brief.sales.lateOrders, short = orders.shortages.%Get(0)
	if $isobject(short) {
		set in = short.inbound.%Get(0)
		do out.%Push({"area":"store orders", "headline":("Pack "_orders.packable_" of "_orders.lateOrders_" late store orders today"), "detail":(orders.blocked_" order(s) wait for "_short.itemName_" ("_short.shortQuantity_" short; partial shipments are not netted, so this is conservative)."_$select($isobject(in):" Next inbound: "_in.supplier_" shipment "_$extract(in.shipmentId, 1, 8)_", ETA "_in.eta_".", 1:" No inbound shipment carries it: place a purchase order."))})
	} elseif orders.lateOrders > 0 {
		do out.%Push({"area":"store orders", "headline":("Pack all "_orders.lateOrders_" late store orders today"), "detail":"Shippable stock covers every component in their bills of materials."})
	}
	set hum = brief.humidity
	if $isobject(hum.issue) {
		set zone = hum.zones.%Get(0)
		do out.%Push({"area":"humidity", "headline":("Damp spell ahead: peak "_hum.peak_"% RH"), "detail":("From "_hum.issue.data.from_" to "_hum.issue.data.to_". Walk "_$select($isobject(zone):zone.name, 1:"the dock doors")_" first and move "_hum.issue.data.sensitiveLots_" sensitive lots away from draft zones.")})
	} else {
		do out.%Push({"area":"humidity", "headline":("No humidity alert: peak "_hum.peak_"% RH in the next 72h"), "detail":("Below the "_hum.warn_"% warning threshold of the humidity KPI.")})
	}
	quit out
}

}
