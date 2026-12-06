/// One-call setup used by setup.sh:
///   do ##class(CrunchCo.Setup.Installer).Run("/home/irisowner/crunchco/.data/dataset/")
/// Loads the contest dataset into SCO, builds the cubes, registers the Business
/// KPIs, wires the humidity pipeline into the SCO production, raises the KPI
/// issues and prints one CHECK line per task.
Class CrunchCo.Setup.Installer
{

ClassMethod Run(datasetDir As %String = "", weatherUrl As %String = "") As %Status
{
	set sc = $$$OK
	try {
		set:weatherUrl'="" ^CrunchCo.Config("weatherBaseUrl") = weatherUrl
		$$$ThrowOnError(##class(CrunchCo.Humidity.Weather).EnsureSSL())
		$$$ThrowOnError(..WebApps())
		$$$ThrowOnError(..LoadDataset(datasetDir))
		$$$ThrowOnError(..BuildCubes())
		$$$ThrowOnError(##class(CrunchCo.Setup.KPIs).Install(.n))
		write "KPIs registered: ", n, !
		$$$ThrowOnError(##class(CrunchCo.Humidity.Alerts).LoadZones("", .z))
		write "Zone sensor readings: ", z, !
		$$$ThrowOnError(##class(CrunchCo.Setup.Production).Install())
		$$$ThrowOnError(##class(CrunchCo.Setup.Production).RunWeatherNow())
		$$$ThrowOnError(..RaiseKpiIssues())
		$$$ThrowOnError(##class(CrunchCo.Setup.Dashboard).Install())
		do ..Check()
	} catch ex {
		set sc = ex.AsStatus()
		write "SETUP FAILED: ", $system.Status.GetErrorText(sc), !
	}
	quit sc
}

/// /crunchco/api (REST, CrunchCo.API.Dispatch) and /crunchco (the brief page).
/// Unauthenticated so the demo opens without a login; the container is a local
/// development instance of SCO Community Edition.
ClassMethod WebApps(webDir As %String = "/home/irisowner/crunchco/web/") As %Status
{
	new $namespace
	set $namespace = "%SYS"
	set api("NameSpace") = "SC", api("DispatchClass") = "CrunchCo.API.Dispatch"
	set api("AutheEnabled") = 64, api("MatchRoles") = ":%All", api("Enabled") = 1
	set api("Description") = "CrunchCo Monday Morning Brief REST API"
	set web("NameSpace") = "SC", web("Path") = webDir, web("ServeFiles") = 1, web("Recurse") = 1
	set web("AutheEnabled") = 64, web("MatchRoles") = ":%All", web("Enabled") = 1
	set web("Description") = "CrunchCo Monday Morning Brief", web("CookiePath") = "/crunchco/"
	for app="/crunchco/api","/crunchco" {
		kill props
		if app = "/crunchco/api" { merge props = api } else { merge props = web }
		if ##class(Security.Applications).Exists(app) {
			set sc = ##class(Security.Applications).Modify(app, .props)
		} else {
			set sc = ##class(Security.Applications).Create(app, .props)
		}
		quit:$$$ISERR(sc)
	}
	quit:$$$ISERR(sc) sc
	// let the SCO namespace's web application open IRIS BI dashboards (Task 4)
	set bi("DeepSeeEnabled") = 1
	quit ##class(Security.Applications).Modify("/csp/sc", .bi)
}

/// Load the CrunchCo CSVs with SCO's own loader. The contest BOM file needs its
/// headers and booleans rewritten first (done in Embedded Python).
ClassMethod LoadDataset(dir As %String = "") As %Status
{
	&sql(SELECT COUNT(*) INTO :n FROM SC_Data.SupplyShipment)
	if n > 0 {
		write "Dataset already loaded (", n, " supply shipments)", !
		quit $$$OK
	}
	if dir = "" {
		set sc = ..DownloadDataset(.dir)
		quit:$$$ISERR(sc) sc
	}
	set:$extract(dir, *)'="/" dir = dir_"/"
	set work = ##class(%File).NormalizeDirectory(##class(%File).GetDirectory(##class(%File).TempFilename("csv"))_"crunchco-dataset")
	do ##class(%File).CreateDirectoryChain(work)
	set rs = ##class(%File).FileSetFunc(dir, "*.csv")
	while rs.%Next() {
		set name = ##class(%File).GetFilename(rs.Name)
		if $zconvert(name, "L") = "bom.csv" {
			set rows = ##class(CrunchCo.Analytics.SupplierStats).PrepareBOM(rs.Name, work_"bom.csv")
		} else {
			do ##class(%File).CopyFile(rs.Name, work_name)
		}
	}
	do ##class(SC.Core.Util.DataLoader).LoadData(work)
	do ##class(SC.Core.Util.DataLoader).LoadBOM(work)
	write !
	quit $$$OK
}

/// Contest dataset files, fetched from a pinned commit of the official
/// sc-developer-contest-setup repository (the CSVs are not kept in this repo).
Parameter DATASETURL = "https://raw.githubusercontent.com/isc-chlangle/sc-developer-contest-setup/90f15b90705043aab2cd79092db925acc3604a62/dataset/";

Parameter DATASETFILES = "BOM.csv,carriers.csv,customers.csv,demandPlan.csv,inventoryThresholds.csv,locations.csv,productInventory.csv,products.csv,purchaseOrderLines.csv,purchaseOrders.csv,salesOrderLines.csv,salesOrders.csv,salesShipmentLines.csv,salesShipments.csv,suppliers.csv,supplyShipmentLines.csv,supplyShipments.csv";

ClassMethod DownloadDataset(Output dir As %String) As %Status
{
	set dir = ##class(%File).NormalizeDirectory(##class(%File).GetDirectory(##class(%File).TempFilename("csv"))_"crunchco-download")
	do ##class(%File).CreateDirectoryChain(dir)
	set sc = $$$OK, files = $listfromstring(..#DATASETFILES)
	write "Downloading the CrunchCo dataset (", $listlength(files), " files) ...", !
	for i=1:1:$listlength(files) {
		set name = $list(files, i)
		set req = ##class(%Net.HttpRequest).%New()
		set req.Server = "raw.githubusercontent.com", req.Https = 1, req.Port = 443
		set req.SSLConfiguration = ##class(CrunchCo.Humidity.Weather).#SSLCONFIG
		set sc = req.Get("/"_$piece(..#DATASETURL, "/", 4, *)_name)
		quit:$$$ISERR(sc)
		if req.HttpResponse.StatusCode '= 200 { set sc = $$$ERROR($$$GeneralError, name_": HTTP "_req.HttpResponse.StatusCode) quit }
		set file = ##class(%Stream.FileBinary).%New()
		set file.Filename = dir_name
		do file.CopyFrom(req.HttpResponse.Data)
		set sc = file.%Save()
		quit:$$$ISERR(sc)
	}
	quit sc
}

ClassMethod BuildCubes() As %Status
{
	for cube="CrunchCoSupplierDelivery","CrunchCoLotExpiry","CrunchCoSalesOrderHealth","CrunchCoWarehouseHumidity","SalesOrderLineCube" {
		set sc = ##class(%DeepSee.Utils).%BuildCube(cube, 0, 0)
		quit:$$$ISERR(sc)
	}
	quit sc
}

/// Ask SCO to raise one issue per impacted record for the issue-enabled KPIs.
ClassMethod RaiseKpiIssues() As %Status
{
	new %request, %response
	set %request = ##class(%CSP.Request).%New(), %response = ##class(%CSP.Response).%New()
	for kpi="CrunchCoInboundAtRisk","CrunchCoLotsTooSoonToShip" {
		set r = ##class(SC.Core.API.KPI.IssueApiImpl).UpdateKpiIssues({"kpi":(kpi)})
		write "Issues for ", kpi, ": ", $select($isobject(r):r.%ToJSON(), 1:r), !
	}
	quit $$$OK
}

/// One line per task; setup.sh greps for "CHECK".
ClassMethod Check() As %Integer
{
	set failures = 0
	&sql(SELECT COUNT(*) INTO :ss FROM SC_Data.SupplyShipment)
	&sql(SELECT COUNT(*) INTO :bom FROM SC_Data.BOM)
	set failures = failures + ..Line("dataset", (ss=1777)&&(bom=39), ss_" supply shipments, "_bom_" BOM rows")
	set k = ##class(CrunchCo.KPI).Eval("CrunchCoSupplierOnTime")
	set failures = failures + ..Line("task1 supplier KPI", k.value'="", "on-time "_k.value_"% ("_k.raw_"/"_k.base_" delivered shipments)")
	set lot = ##class(CrunchCo.Lots).Next("PART003")
	set failures = failures + ..Line("task2 next lot", $isobject(lot.lot), "PART003 -> "_$select($isobject(lot.lot):lot.lot.lotId_" expires "_lot.lot.expirationDate, 1:"none")_", skipped "_lot.skipped.%Size())
	&sql(SELECT COUNT(*) INTO :hrs FROM CrunchCo_Data.WeatherReading)
	&sql(SELECT COUNT(*) INTO :hi FROM SC_Data.Issue WHERE triggerObjectId = 'CrunchCoHumidityPeak72h' AND status = 'open')
	set peak = ##class(CrunchCo.Humidity.Alerts).PeakNext72h()
	do ##class(CrunchCo.Humidity.Alerts).Thresholds(, .warn)
	// with live weather a dry week legitimately raises no issue
	set failures = failures + ..Line("task3 humidity", (hrs>0)&&((hi>0)||(peak<warn)), hrs_" hourly readings, peak "_peak_"% RH (warning at "_warn_"%), "_hi_" open humidity issue(s)")
	&sql(SELECT COUNT(*) INTO :issues FROM SC_Data.Issue WHERE status = 'open')
	set brief = ##class(CrunchCo.Brief).Build()
	set failures = failures + ..Line("task4 dashboard", brief.decisions.%Size()>=3, brief.kpis.%Size()_" KPIs, "_issues_" open SCO issues, brief ready")
	write $select(failures=0:"CHECK: OK", 1:"CHECK: "_failures_" FAILED"), !
	quit failures
}

ClassMethod Line(name As %String, ok As %Boolean, detail As %String) As %Integer
{
	write "CHECK ", $select(ok:"ok  ", 1:"FAIL"), " ", name, ": ", detail, !
	quit 'ok
}

}
