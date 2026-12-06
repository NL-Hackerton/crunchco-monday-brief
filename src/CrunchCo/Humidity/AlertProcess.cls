/// Evaluates the humidity Business KPI after each ingest and raises or refreshes
/// an SCO issue (Issue Management) when the forecast peak crosses the KPI's
/// warning threshold.
Class CrunchCo.Humidity.AlertProcess Extends Ens.BusinessProcess [ ClassType = persistent ]
{

Method OnRequest(pRequest As CrunchCo.Humidity.AlertRequest, Output pResponse As Ens.Response) As %Status
{
	set sc = ##class(CrunchCo.Humidity.Alerts).Evaluate(pRequest.locationId, .result)
	quit:$$$ISERR(sc) sc
	if result.issueUid '= "" {
		$$$LOGWARNING("Humidity issue "_result.issueUid_": peak "_result.peak_"% between "_result.from_" and "_result.to)
	} else {
		$$$LOGINFO("Humidity peak "_result.peak_"% in the next 72h, below the warning threshold "_result.warn_"%")
	}
	quit $$$OK
}

Storage Default
{
<Type>%Storage.Persistent</Type>
}

}
