/// HTTP access to an Open-Meteo compatible weather API.
Class CrunchCo.Humidity.Weather
{

Parameter SSLCONFIG = "CrunchCoSSL";

/// Fetch hourly humidity, temperature and precipitation for an SCO location.
/// The window runs from asOf - daysBack to asOf + daysAhead (local warehouse time).
ClassMethod Fetch(baseUrl As %String, locationId As %String, daysBack As %Integer = 3, daysAhead As %Integer = 5, Output payload As %DynamicObject) As %Status
{
	set payload = ""
	set sc = ..Coordinates(locationId, .lat, .lon)
	quit:$$$ISERR(sc) sc
	set asOf = ##class(CrunchCo.Config).AsOfH()
	set query = "latitude="_lat_"&longitude="_lon
		_"&hourly=relative_humidity_2m,temperature_2m,precipitation"
		_"&timezone=America%2FNew_York"
		_"&start_date="_$zdate(asOf - daysBack, 3)_"&end_date="_$zdate(asOf + daysAhead, 3)
	set sc = ..Get(baseUrl, "/v1/forecast?"_query, .payload)
	quit:$$$ISERR(sc) sc
	if '$isobject(payload.hourly) || '$isobject(payload.hourly.time) {
		quit $$$ERROR($$$GeneralError, "Weather API answered without hourly data: "_$extract(payload.%ToJSON(), 1, 200))
	}
	quit $$$OK
}

/// Indoor zone sensor readings (CrunchCo dataset, offered by the bundled weather
/// container). Returns $$$OK with an empty list when the source has no /zones.
ClassMethod FetchZones(baseUrl As %String, daysBack As %Integer = 3, daysAhead As %Integer = 5, Output readings As %DynamicArray) As %Status
{
	set readings = []
	set asOf = ##class(CrunchCo.Config).AsOfH()
	set sc = ..Get(baseUrl, "/zones?start_date="_$zdate(asOf - daysBack, 3)_"&end_date="_$zdate(asOf + daysAhead, 3), .payload)
	quit:$$$ISERR(sc) $$$OK
	set:$isobject(payload.readings) readings = payload.readings
	quit $$$OK
}

ClassMethod Coordinates(locationId As %String, Output lat As %String, Output lon As %String) As %Status
{
	set (lat, lon) = ""
	&sql(SELECT latitude, longitude, coordinates INTO :lat, :lon, :coords FROM SC_Data.Location WHERE uid = :locationId)
	quit:SQLCODE'=0 $$$ERROR($$$GeneralError, "SCO location "_locationId_" not found")
	if (lat = "") || (lon = "") {
		set lat = $zstrip($piece(coords, ",", 1), "<>W"), lon = $zstrip($piece(coords, ",", 2), "<>W")
	}
	quit:(lat="")||(lon="") $$$ERROR($$$GeneralError, "SCO location "_locationId_" has no coordinates")
	quit $$$OK
}

ClassMethod Get(baseUrl As %String, path As %String, Output json As %DynamicObject) As %Status
{
	set json = ""
	set:baseUrl="" baseUrl = ##class(CrunchCo.Config).Get("weatherBaseUrl")
	do ##class(%Net.URLParser).Decompose(baseUrl, .parts)
	set req = ##class(%Net.HttpRequest).%New()
	set req.Server = parts("host")
	set req.Timeout = 30
	if $zconvert($get(parts("scheme")), "L") = "https" {
		set req.Https = 1, req.SSLConfiguration = ..#SSLCONFIG
		set req.Port = $select($get(parts("port"))'="":parts("port"), 1:443)
	} else {
		set:$get(parts("port"))'="" req.Port = parts("port")
	}
	set prefix = $get(parts("path"))
	set:$extract(prefix, *)="/" prefix = $extract(prefix, 1, *-1)
	try {
		set sc = req.Get(prefix_path)
		quit:$$$ISERR(sc)
		if req.HttpResponse.StatusCode '= 200 {
			set sc = $$$ERROR($$$GeneralError, "GET "_baseUrl_prefix_path_" answered HTTP "_req.HttpResponse.StatusCode)
			quit
		}
		set json = ##class(%DynamicAbstractObject).%FromJSON(req.HttpResponse.Data)
	} catch ex {
		set sc = ex.AsStatus()
	}
	quit sc
}

/// Create the client TLS configuration used for https weather sources.
ClassMethod EnsureSSL() As %Status
{
	new $namespace
	set $namespace = "%SYS"
	quit:##class(Security.SSLConfigs).Exists(..#SSLCONFIG) $$$OK
	set props("Description") = "CrunchCo outbound HTTPS"
	set props("Type") = 0
	quit ##class(Security.SSLConfigs).Create(..#SSLCONFIG, .props)
}

}
