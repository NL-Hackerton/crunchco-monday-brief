/// Settings shared by the cubes, the REST API and the humidity production.
/// Values live in ^CrunchCo.Config so they can be changed without recompiling:
///   do ##class(CrunchCo.Config).Set("asOf","2026-12-14")
Class CrunchCo.Config
{

/// The contest snapshot date. The organizers asked entrants to treat it as "today".
Parameter DEFAULTASOF = "2026-12-11";

/// A lot must still be good this many days after the ship date to be packed.
Parameter DEFAULTMINSHELFDAYS = 21;

/// Relative humidity (%) at which the watching threshold of the humidity KPI starts.
Parameter DEFAULTHUMIDITYWATCH = 75;

/// Relative humidity (%) at which a humidity issue is raised.
Parameter DEFAULTHUMIDITYWARN = 85;

/// The warehouse the whole application is about.
Parameter WAREHOUSE = "LOC-WARE-001";

/// Product families that go stale or bloom in damp air.
Parameter SENSITIVEFAMILIES = "Baked,Confection,Peppermint,Popcorn,Pretzels";

ClassMethod Get(key As %String) As %String
{
	set default = $case(key,
		"asOf":..#DEFAULTASOF,
		"minShelfDays":..#DEFAULTMINSHELFDAYS,
		"humidityWatch":..#DEFAULTHUMIDITYWATCH,
		"humidityWarn":..#DEFAULTHUMIDITYWARN,
		"weatherBaseUrl":"http://weather:8080",
		:"")
	quit $get(^CrunchCo.Config(key), default)
}

ClassMethod Set(key As %String, value As %String) As %Status
{
	set ^CrunchCo.Config(key) = value
	quit $$$OK
}

/// asOf as a $horolog day number.
ClassMethod AsOfH() As %Integer
{
	quit $zdateh(..Get("asOf"), 3)
}

/// Whole days from asOf to a timestamp ("YYYY-MM-DD hh:mm:ss"); negative if before asOf.
ClassMethod DaysFromAsOf(ts As %String) As %Integer
{
	quit:ts="" ""
	quit $zdateh($piece(ts, " ", 1), 3) - ..AsOfH()
}

ClassMethod Warehouse() As %String
{
	quit ..#WAREHOUSE
}

ClassMethod IsSensitiveFamily(family As %String) As %Boolean
{
	quit:family="" 0
	quit ($listfind($listfromstring(..#SENSITIVEFAMILIES), family) > 0)
}

}
