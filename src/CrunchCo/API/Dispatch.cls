/// REST API of the CrunchCo Monday Morning Brief (web application /crunchco/api).
Class CrunchCo.API.Dispatch Extends %CSP.REST
{

Parameter CONTENTTYPE = "application/json";

Parameter CHARSET = "utf-8";

Parameter HandleCorsRequest = 1;

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
<Route Url="/health" Method="GET" Call="Health"/>
<Route Url="/brief" Method="GET" Call="Brief"/>
<Route Url="/lots/next" Method="GET" Call="NextLot"/>
<Route Url="/lots/next/:item" Method="GET" Call="NextLot"/>
<Route Url="/lots/picklist" Method="GET" Call="PickList"/>
<Route Url="/suppliers" Method="GET" Call="Suppliers"/>
<Route Url="/kpi/:name" Method="GET" Call="KPI"/>
<Route Url="/humidity" Method="GET" Call="Humidity"/>
<Route Url="/humidity/refresh" Method="POST" Call="RefreshHumidity"/>
<Route Url="/issues/:uid/close" Method="POST" Call="CloseIssue"/>
</Routes>
}

ClassMethod Health() As %Status
{
	quit ..Reply({"status":"ok", "asOf":(##class(CrunchCo.Config).Get("asOf")), "sco":($get(^SC.Core.Version, "1.7.3"))})
}

ClassMethod Brief() As %Status
{
	// the cubes and KPIs are built for the configured asOf, so the brief uses it too
	quit ..Reply(##class(CrunchCo.Brief).Build())
}

/// GET /lots/next?item=PART003&asOf=2026-12-11&minDays=21  (or /lots/next/PART003)
ClassMethod NextLot(item As %String = "") As %Status
{
	set:item="" item = $get(%request.Data("item", 1))
	if item = "" {
		set %response.Status = ..#HTTP400BADREQUEST
		quit ..Reply({"error":"item is required, e.g. /crunchco/api/lots/next?item=PART003"})
	}
	set result = ##class(CrunchCo.Lots).Next(item, $get(%request.Data("asOf", 1)), $get(%request.Data("minDays", 1)), $get(%request.Data("site", 1)))
	if result.error '= "" {
		set %response.Status = ..#HTTP400BADREQUEST
	} elseif result.lot = "" {
		set %response.Status = ..#HTTP404NOTFOUND
	}
	quit ..Reply(result)
}

ClassMethod PickList() As %Status
{
	quit ..Reply(##class(CrunchCo.Lots).PickList($get(%request.Data("asOf", 1)), $get(%request.Data("minDays", 1))))
}

ClassMethod Suppliers() As %Status
{
	quit ..Reply(##class(CrunchCo.Brief).Suppliers(##class(CrunchCo.Config).Get("asOf")))
}

ClassMethod KPI(name As %String) As %Status
{
	set result = ##class(CrunchCo.KPI).Eval(name, $get(%request.Data("expand", 1)))
	set:result.error'="" %response.Status = ..#HTTP404NOTFOUND
	quit ..Reply(result)
}

ClassMethod Humidity() As %Status
{
	quit ..Reply(##class(CrunchCo.Brief).Humidity())
}

/// Run the weather Business Service once now (instead of waiting for its poll).
ClassMethod RefreshHumidity() As %Status
{
	set sc = ##class(CrunchCo.Setup.Production).RunWeatherNow()
	if $$$ISERR(sc) {
		set %response.Status = ..#HTTP500INTERNALSERVERERROR
		quit ..Reply({"error":($system.Status.GetErrorText(sc))})
	}
	quit ..Reply(##class(CrunchCo.Brief).Humidity())
}

/// Close an SCO issue through SCO's Issue Management API implementation,
/// recording what Sam did. Body: {"comment": "..."}
ClassMethod CloseIssue(uid As %String) As %Status
{
	set body = {}
	try { set:$isobject(%request.Content) body = ##class(%DynamicAbstractObject).%FromJSON(%request.Content) } catch {}
	set comment = $extract($zstrip(body.comment, "<>W"), 1, 200)
	set:comment="" comment = "Handled from the CrunchCo Monday Morning Brief"
	set result = ##class(SC.Core.API.KPI.IssueApiImpl).CloseIssue(uid, {"comment":(comment)}, .code)
	set:$get(code)'="" %response.Status = code
	quit ..Reply($select($isobject(result):result, 1:{"uid":(uid), "result":(result)}))
}

ClassMethod Reply(obj As %DynamicAbstractObject) As %Status
{
	write obj.%ToJSON()
	quit $$$OK
}

}
