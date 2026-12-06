/// Humidity KPI evaluation and SCO issue handling (Task 3).
Class CrunchCo.Humidity.Alerts
{

Parameter KPI = "CrunchCoHumidityPeak72h";

Parameter CUBE = "CrunchCoWarehouseHumidity";

/// Rebuild the humidity cube, read the KPI and raise or refresh the issue.
/// result: {peak, watch, warn, from, to, hoursAbove, issueUid, sensitiveLots, sensitiveQuantity, zones}
ClassMethod Evaluate(locationId As %String, Output result As %DynamicObject) As %Status
{
	set result = {"locationId":(locationId), "issueUid":""}
	set sc = ##class(%DeepSee.Utils).%BuildCube(..#CUBE, 0, 0)
	quit:$$$ISERR(sc) sc
	do ..Thresholds(.watch, .warn)
	set result.watch = watch, result.warn = warn
	set result.peak = ..PeakNext72h()
	do ..Window(locationId, warn, .from, .to, .hours)
	set result.from = from, result.to = to, result.hoursAbove = hours
	if (result.peak '= "") && (result.peak >= warn) && (from '= "") {
		set sc = ..RaiseIssue(locationId, result)
		quit:$$$ISERR(sc) sc
	}
	// a spell that is no longer in the forecast window (or a different spell) is closed
	quit ..CloseOtherIssues(locationId, result.issueUid)
}

/// KPI thresholds as stored in the SCO KPI definition (falls back to config).
ClassMethod Thresholds(Output watch As %Numeric, Output warn As %Numeric)
{
	set watch = ##class(CrunchCo.Config).Get("humidityWatch")
	set warn = ##class(CrunchCo.Config).Get("humidityWarn")
	try {
		set def = ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiDefinitionByName(..#KPI)
		if $isobject(def) {
			set:def.watchingThreshold'="" watch = def.watchingThreshold
			set:def.warningThreshold'="" warn = def.warningThreshold
		}
	} catch {}
}

/// The KPI value: peak hourly RH in the Next72h window of the humidity cube.
ClassMethod PeakNext72h() As %Numeric
{
	set mdx = "SELECT [Measures].[maxRH] ON 0 FROM ["_..#CUBE_"] %FILTER [window].[H1].[window].&[Next72h]"
	set rs = ##class(%DeepSee.ResultSet).%ExecuteDirect(mdx, , .sc)
	quit:$$$ISERR(sc) ""
	quit rs.%GetOrdinalValue(1)
}

/// First and last hour at or above the warning threshold in the next 72 hours.
ClassMethod Window(locationId As %String, warn As %Numeric, Output from As %String, Output to As %String, Output hours As %Integer)
{
	set asOf = ##class(CrunchCo.Config).Get("asOf")_" 00:00:00"
	set until = $zdate(##class(CrunchCo.Config).AsOfH() + 3, 3)_" 00:00:00"
	&sql(SELECT MIN(observedAt), MAX(observedAt), COUNT(*) INTO :from, :to, :hours
		FROM CrunchCo_Data.WeatherReading
		WHERE locationId = :locationId AND observedAt >= :asOf AND observedAt < :until AND relativeHumidity >= :warn)
	if (SQLCODE '= 0) || (hours = 0) set (from, to) = "", hours = 0
}

/// Upsert one open issue per humid spell (keyed by its first day) on the warehouse
/// Location. issueData carries what Sam needs: the spell, the exposed stock and
/// the zones to check first.
ClassMethod RaiseIssue(locationId As %String, result As %DynamicObject) As %Status
{
	set uid = "HUMIDITY-"_locationId_"-"_$translate($piece(result.from, " "), "-")
	set result.issueUid = uid
	do ..SensitiveStock(.lots, .qty)
	set result.sensitiveLots = lots, result.sensitiveQuantity = qty
	set result.zones = ..ZonePeaks(result.from, result.to)
	// issueData is limited to 512 characters: keep it to the facts
	set zones = []
	set iter = result.zones.%GetIterator()
	while iter.%GetNext(, .z) { do zones.%Push([(z.zone), (z.peakRH)]) }
	set data = {
		"kpi": (..#KPI), "peakRH": (result.peak), "warn": (result.warn),
		"from": (result.from), "to": (result.to), "hours": (result.hoursAbove),
		"sensitiveLots": (lots), "sensitiveQty": (qty), "zones": (zones)
	}
	set id = ""
	&sql(SELECT ID INTO :id FROM SC_Data.Issue WHERE uid = :uid)
	set issue = $select(SQLCODE=0:##class(SC.Data.Issue).%OpenId(id), 1:##class(SC.Data.Issue).%New())
	quit:'$isobject(issue) $$$ERROR($$$GeneralError, "Cannot open issue "_uid)
	set issue.uid = uid
	set issue.description = "High humidity forecast at the warehouse: peak "_result.peak_"% RH"
	set issue.impactedObjectType = "Location"
	set issue.impactedObjectId = locationId
	set issue.triggerType = "KPI"
	set issue.triggerObjectId = ..#KPI
	set issue.issueCategory = "Humidity"
	set issue.severity = $select(result.peak >= 95:3, 1:2)
	set issue.urgency = 3
	set issue.source = "CrunchCo.Humidity.AlertProcess"
	set issue.issueData = data.%ToJSON()
	// a spell that was auto-closed because it left the forecast window opens again;
	// an issue Sam closed by hand stays closed
	if (issue.status = "") || ((issue.status = "closed") && (issue.resolutionType = "noLongerValid")) {
		set issue.status = "open", issue.resolutionType = "", issue.resolutionNote = "", issue.closeTime = ""
	}
	quit issue.%Save()
}

ClassMethod CloseOtherIssues(locationId As %String, keepUid As %String) As %Status
{
	set sc = $$$OK
	set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM SC_Data.Issue WHERE triggerObjectId = ? AND impactedObjectId = ? AND status = 'open' AND uid <> ?", ..#KPI, locationId, keepUid)
	while rs.%Next() {
		set issue = ##class(SC.Data.Issue).%OpenId(rs.ID)
		continue:'$isobject(issue)
		set issue.status = "closed"
		set issue.closeTime = $zdatetime($horolog, 3)
		set issue.resolutionType = "noLongerValid"
		set issue.resolutionNote = "Humidity forecast is back below the KPI warning threshold"
		set sc = issue.%Save()
		quit:$$$ISERR(sc)
	}
	quit sc
}

/// Humidity-sensitive stock (cookies, chocolate, candy canes, ...) in the warehouse.
ClassMethod SensitiveStock(Output lots As %Integer, Output qty As %Numeric)
{
	set (lots, qty) = 0
	set wh = ##class(CrunchCo.Config).#WAREHOUSE
	set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT i.quantity, p.productFamily FROM SC_Data.ProductInventory i JOIN SC_Data.Product p ON p.uid = i.productId WHERE i.siteLocationId = ? AND i.quantity > 0", wh)
	while rs.%Next() {
		continue:'##class(CrunchCo.Config).IsSensitiveFamily(rs.productFamily)
		set lots = lots + 1, qty = qty + rs.quantity
	}
}

/// Peak indoor RH per warehouse zone during the spell, highest first.
ClassMethod ZonePeaks(from As %String, to As %String) As %DynamicArray
{
	set out = []
	set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT zone, MAX(%EXACT(zoneName)) AS zoneName, MAX(relativeHumidity) AS peak FROM CrunchCo_Data.ZoneReading WHERE observedAt BETWEEN ? AND ? GROUP BY zone ORDER BY MAX(relativeHumidity) DESC", from, to)
	while rs.%Next() {
		do out.%Push({"zone":(rs.zone), "name":(rs.zoneName), "peakRH":(+rs.peak)})
	}
	quit out
}

/// Load the zone sensor dataset (own dataset) into CrunchCo.Data.ZoneReading.
ClassMethod LoadZones(baseUrl As %String = "", Output count As %Integer) As %Status
{
	set count = 0
	set sc = ##class(CrunchCo.Humidity.Weather).FetchZones(baseUrl, 3, 5, .readings)
	quit:$$$ISERR(sc) sc
	set iter = readings.%GetIterator()
	while iter.%GetNext(, .r) {
		set at = $translate(r.time, "T", " ")_":00"
		set obj = ##class(CrunchCo.Data.ZoneReading).ZoneTimeOpen(r.zone, at)
		set:'$isobject(obj) obj = ##class(CrunchCo.Data.ZoneReading).%New()
		set obj.zone = r.zone, obj.zoneName = r.zoneName, obj.observedAt = at, obj.relativeHumidity = r."relative_humidity"
		set sc = obj.%Save()
		quit:$$$ISERR(sc)
		set count = count + 1
	}
	quit sc
}

}
