/// Adds the humidity Data Integration hosts to SCO's own interoperability
/// production (the same place SCO Workbench deploys its pipelines).
Class CrunchCo.Setup.Production
{

Parameter PRODUCTION = "SC.Core.BP.SCDefaultProduction";

Parameter SERVICE = "CrunchCo.Humidity.WeatherService";

ClassMethod Install(baseUrl As %String = "") As %Status
{
	set prod = ##class(Ens.Config.Production).%OpenId(..#PRODUCTION)
	quit:'$isobject(prod) $$$ERROR($$$GeneralError, "SCO production "_..#PRODUCTION_" not found")
	do ..AddItem(prod, "CrunchCo.Humidity.IngestProcess", "CrunchCo.Humidity.IngestProcess", 1, 1)
	do ..AddItem(prod, "CrunchCo.Humidity.AlertProcess", "CrunchCo.Humidity.AlertProcess", 1, 1)
	set svc = ..AddItem(prod, ..#SERVICE, ..#SERVICE, 1, 1)
	// poll once an hour; the first poll runs when the host starts
	do ..SetSetting(svc, "Adapter", "CallInterval", 3600)
	do:baseUrl'="" ..SetSetting(svc, "Host", "BaseUrl", baseUrl)
	set sc = prod.%Save()
	quit:$$$ISERR(sc) sc
	// keep the class definition in step so a recompile of the production keeps the items
	set sc = prod.SaveToClass()
	quit:$$$ISERR(sc) sc
	quit ##class(Ens.Director).UpdateProduction(30, 1)
}

ClassMethod AddItem(prod As Ens.Config.Production, name As %String, class As %String, enabled As %Boolean, poolSize As %Integer) As Ens.Config.Item
{
	for i=1:1:prod.Items.Count() {
		set item = prod.Items.GetAt(i)
		quit:item.Name=name
		set item = ""
	}
	if '$isobject($get(item)) {
		set item = ##class(Ens.Config.Item).%New()
		set item.Name = name
		do prod.Items.Insert(item)
	}
	set item.ClassName = class, item.Enabled = enabled, item.PoolSize = poolSize
	set item.Category = "CrunchCo"
	quit item
}

ClassMethod SetSetting(item As Ens.Config.Item, target As %String, name As %String, value As %String)
{
	for i=1:1:item.Settings.Count() {
		set s = item.Settings.GetAt(i)
		if (s.Name = name) && (s.Target = target) { set s.Value = value  quit }
		set s = ""
	}
	quit:$isobject($get(s))
	set s = ##class(Ens.Config.Setting).%New()
	set s.Name = name, s.Target = target, s.Value = value
	do item.Settings.Insert(s)
}

/// Poll the weather source once, synchronously, through the production.
ClassMethod RunWeatherNow() As %Status
{
	set sc = ##class(Ens.Director).CreateBusinessService(..#SERVICE, .service)
	quit:$$$ISERR(sc) sc
	quit service.ProcessInput("")
}

}
