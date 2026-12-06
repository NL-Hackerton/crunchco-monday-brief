/// Task 2: pick the in-stock lot that expires next while it can still be shipped.
Class CrunchCo.Lots
{

/// Next lot for an item at a site.
/// A lot qualifies when quantity > 0 and its expiration day is on or after
/// asOf + minDays (calendar days; a lot expiring exactly on asOf + minDays is
/// still shippable). Among qualifying lots the earliest expiration wins; ties
/// go to the larger quantity. Returns {item, asOf, minDays, cutoff, lot, skipped[]}.
ClassMethod Next(item As %String, asOf As %String = "", minDays As %Integer = "", site As %String = "") As %DynamicObject
{
	set:asOf="" asOf = ##class(CrunchCo.Config).Get("asOf")
	set:minDays="" minDays = ##class(CrunchCo.Config).Get("minShelfDays")
	set:site="" site = ##class(CrunchCo.Config).#WAREHOUSE
	set asOfH = $zdateh(asOf, 3, , , , , , , "")
	if asOfH = "" quit {"error":"asOf must be YYYY-MM-DD", "asOf":(asOf)}
	if (minDays '? 1.3N) quit {"error":"minDays must be a whole number of days (0-999)", "minDays":(minDays)}
	set cutoffH = asOfH + minDays
	set out = {"item":(item), "itemName":(##class(CrunchCo.Cube.Fn).ProductName(item)), "site":(site), "asOf":(asOf), "minDays":(+minDays), "cutoff":($zdate(cutoffH, 3)), "lot":null, "skipped":[]}
	set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, lotNumber, quantity, expirationDate FROM SC_Data.ProductInventory WHERE productId = ? AND siteLocationId = ? AND quantity > 0 ORDER BY expirationDate, quantity DESC", item, site)
	if rs.%SQLCODE < 0 quit {"error":(rs.%Message)}
	while rs.%Next() {
		set exp = rs.expirationDate
		set lot = {"lotId":(rs.uid), "lotNumber":(rs.lotNumber), "quantity":(+rs.quantity), "expirationDate":(exp)}
		if exp = "" {
			// no expiry recorded: shippable, but only after dated lots are used
			set:out.lot="" noExpiry = lot
			continue
		}
		set expH = $zdateh($piece(exp, " "), 3)
		set lot.daysLeft = expH - asOfH
		if expH < asOfH {
			set lot.reason = "expired"
			do out.skipped.%Push(lot)
		} elseif expH < cutoffH {
			set lot.reason = "expires within "_minDays_" days"
			do out.skipped.%Push(lot)
		} elseif out.lot = "" {
			set out.lot = lot
		}
	}
	if (out.lot = "") && $isobject($get(noExpiry)) set out.lot = noExpiry
	quit out
}

/// Pick list: the next lot for every item in stock at the site.
ClassMethod PickList(asOf As %String = "", minDays As %Integer = "") As %DynamicArray
{
	set list = []
	set site = ##class(CrunchCo.Config).#WAREHOUSE
	set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT productId FROM SC_Data.ProductInventory WHERE siteLocationId = ? AND quantity > 0 ORDER BY productId", site)
	while rs.%Next() {
		do list.%Push(..Next(rs.productId, asOf, minDays, site))
	}
	quit list
}

}
