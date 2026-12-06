/// Regression tests for the KPI values, the humidity issue and the brief, on the
/// contest snapshot (asOf 2026-12-11) and the bundled weather stand-in. Run with:
///   do ##class(CrunchCo.Tests.KPITest).Run()
Class CrunchCo.Tests.KPITest Extends %UnitTest.TestCase
{

Method TestSupplierOnTime()
{
	set k = ##class(CrunchCo.KPI).Eval("CrunchCoSupplierOnTime")
	do $$$AssertEquals(k.raw, 994, "on-time delivered shipments")
	do $$$AssertEquals(k.base, 1667, "delivered shipments")
	do $$$AssertEquals(k.value, "59.6", "one decimal, not rounded up")
	do $$$AssertEquals(k.state, "warning", "below the 65% warning threshold")
	set bySupplier = ##class(CrunchCo.KPI).Eval("CrunchCoSupplierOnTime", "supplier")
	do $$$AssertEquals(bySupplier.rows.%Size(), 6, "one row per supplier")
}

Method TestCountsOnSnapshot()
{
	do $$$AssertEquals(##class(CrunchCo.KPI).Eval("CrunchCoInboundAtRisk").value, 23, "in-transit shipments past commitment")
	do $$$AssertEquals(##class(CrunchCo.KPI).Eval("CrunchCoLotsTooSoonToShip").value, 59, "lots that cannot ship")
	do $$$AssertEquals(##class(CrunchCo.KPI).Eval("CrunchCoLateSalesOrders").value, 93, "late store orders")
}

Method TestHumidityIssueIsIdempotent()
{
	set sc = ##class(CrunchCo.Humidity.Alerts).Evaluate("LOC-WARE-001", .first)
	do $$$AssertStatusOK(sc)
	do $$$AssertTrue(first.peak >= first.warn, "the storm crosses the warning threshold")
	set sc = ##class(CrunchCo.Humidity.Alerts).Evaluate("LOC-WARE-001", .second)
	do $$$AssertStatusOK(sc)
	do $$$AssertEquals(second.issueUid, first.issueUid, "same spell, same issue")
	&sql(SELECT COUNT(*) INTO :n FROM SC_Data.Issue WHERE triggerObjectId = 'CrunchCoHumidityPeak72h' AND status = 'open')
	do $$$AssertEquals(n, 1, "exactly one open humidity issue")
}

/// Closing from the brief uses SCO Issue Management; a humidity spell that was
/// auto-closed (noLongerValid) opens again, one closed by Sam stays closed.
Method TestIssueLifecycle()
{
	set sc = ##class(CrunchCo.Humidity.Alerts).Evaluate("LOC-WARE-001", .r)
	set uid = r.issueUid
	do $$$AssertNotEquals(uid, "")
	set issue = ##class(SC.Data.Issue).uidIndexOpen(uid)
	set issue.status = "closed", issue.resolutionType = "noLongerValid"
	do issue.%Save()
	do ##class(CrunchCo.Humidity.Alerts).Evaluate("LOC-WARE-001", .r)
	set issue = ##class(SC.Data.Issue).uidIndexOpen(uid)
	do $$$AssertEquals(issue.status, "open", "auto-closed spell reopens")
	new %request, %response
	set %request = ##class(%CSP.Request).%New(), %response = ##class(%CSP.Response).%New()
	do ##class(SC.Core.API.KPI.IssueApiImpl).CloseIssue(uid, {"comment":"checked by test"}, .code)
	do ##class(CrunchCo.Humidity.Alerts).Evaluate("LOC-WARE-001", .r)
	set issue = ##class(SC.Data.Issue).uidIndexOpen(uid)
	do $$$AssertEquals(issue.status, "closed", "an issue closed by Sam stays closed")
	// leave the demo as setup.sh left it
	set issue.status = "open", issue.resolutionType = "", issue.resolutionNote = ""
	do $$$AssertStatusOK(issue.%Save())
}

Method TestBriefDecisions()
{
	set b = ##class(CrunchCo.Brief).Build()
	do $$$AssertEquals(b.decisions.%Size(), 4, "suppliers, stock, store orders, humidity")
	do $$$AssertEquals(b.sales.lateOrders.lateOrders, 93)
	do $$$AssertEquals(b.sales.lateOrders.packable + b.sales.lateOrders.blocked, 93, "every late order is either packable or waiting")
	do $$$AssertEquals(b.sales.lateOrders.shortages.%Get(0).item, "PART001", "candy canes block baskets")
	do $$$AssertEquals(b.decisions.%Get(0).area, "suppliers")
	do $$$AssertEquals(b.suppliers.atRisk.%Size(), 23)
}

ClassMethod Run() As %Status
{
	set ^UnitTestRoot = ##class(%File).NormalizeDirectory(##class(%File).GetDirectory(##class(%File).TempFilename("t")))
	quit ##class(%UnitTest.Manager).DebugRunTestCase("", $classname(), "/nodelete/noload", "")
}

}
