/// Data Integration source for Task 3. Polls an external weather API (Open-Meteo
/// or the bundled offline stand-in with the same JSON shape) for the warehouse
/// coordinates stored on its SCO Location, sends every hourly value through the
/// ingest pipeline, then asks the alert process to evaluate the humidity KPI.
Class CrunchCo.Humidity.WeatherService Extends Ens.BusinessService
{

Parameter ADAPTER = "Ens.InboundAdapter";

/// Base URL of an Open-Meteo compatible API, e.g. https://api.open-meteo.com
/// or http://weather:8080 (offline stand-in). Empty = CrunchCo.Config weatherBaseUrl.
Property BaseUrl As %String(MAXLEN = 256);

/// SCO location (SC.Data.Location uid) whose coordinates are used.
Property LocationId As %String [ InitialExpression = "LOC-WARE-001" ];

/// Days before / after asOf to request.
Property DaysBack As %Integer [ InitialExpression = 3 ];

Property DaysAhead As %Integer [ InitialExpression = 5 ];

Property IngestTarget As Ens.DataType.ConfigName [ InitialExpression = "CrunchCo.Humidity.IngestProcess" ];

Property AlertTarget As Ens.DataType.ConfigName [ InitialExpression = "CrunchCo.Humidity.AlertProcess" ];

Parameter SETTINGS = "BaseUrl:Basic,LocationId:Basic,DaysBack:Basic,DaysAhead:Basic,IngestTarget:Basic:selector?context={Ens.ContextSearch/ProductionItems?targets=1&productionName=@productionId},AlertTarget:Basic:selector?context={Ens.ContextSearch/ProductionItems?targets=1&productionName=@productionId}";

Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
	set sc = ##class(CrunchCo.Humidity.Weather).Fetch(..BaseUrl, ..LocationId, ..DaysBack, ..DaysAhead, .payload)
	quit:$$$ISERR(sc) sc
	set source = $select(payload.source'="":payload.source, 1:"open-meteo")
	set times = payload.hourly.time, rh = payload.hourly."relative_humidity_2m"
	set temp = payload.hourly."temperature_2m", rain = payload.hourly.precipitation
	set count = 0
	for i=0:1:times.%Size()-1 {
		set req = ##class(CrunchCo.Humidity.ReadingRequest).%New()
		set req.locationId = ..LocationId
		set req.observedAt = $translate(times.%Get(i), "T", " ")_":00"
		set req.relativeHumidity = rh.%Get(i)
		set:$isobject(temp) req.temperature = temp.%Get(i)
		set:$isobject(rain) req.precipitation = rain.%Get(i)
		set req.source = source
		set sc = ..SendRequestSync(..IngestTarget, req)
		quit:$$$ISERR(sc)
		set count = count + 1
	}
	quit:$$$ISERR(sc) sc
	$$$LOGINFO("Ingested "_count_" hourly readings for "_..LocationId_" from "_source)
	set alert = ##class(CrunchCo.Humidity.AlertRequest).%New()
	set alert.locationId = ..LocationId
	set alert.readings = count
	quit ..SendRequestSync(..AlertTarget, alert)
}

}
