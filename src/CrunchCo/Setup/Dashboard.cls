/// Task 4: IRIS BI dashboard "CrunchCo/Warehouse Monday Morning" built from the
/// CrunchCo cubes, SCO's SalesOrderLineCube and SCO's IssueCube.
/// Open it at /csp/sc/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=CrunchCo/Warehouse%20Monday%20Morning.dashboard
Class CrunchCo.Setup.Dashboard
{

Parameter FOLDER = "CrunchCo";

Parameter DASHBOARD = "Warehouse Monday Morning";

/// name ^ cube ^ chart type ^ title ^ MDX
XData Pivots [ MimeType = application/json ]
{
[
 {"name":"Supplier on-time rate","cube":"CrunchCoSupplierDelivery","chart":"barChart",
  "mdx":"SELECT [Measures].[onTime] ON 0, [supplier].[H1].[name].Members ON 1 FROM [CrunchCoSupplierDelivery] %FILTER [delivered].[H1].[delivered].&[Yes]"},
 {"name":"Inbound shipments by outcome","cube":"CrunchCoSupplierDelivery","chart":"pieChart",
  "mdx":"SELECT [Measures].[shipments] ON 0, [outcome].[H1].[outcome].Members ON 1 FROM [CrunchCoSupplierDelivery]"},
 {"name":"In-transit shipments past commitment by supplier","cube":"CrunchCoSupplierDelivery","chart":"barChart",
  "mdx":"SELECT [Measures].[shipments] ON 0, NON EMPTY [supplier].[H1].[name].Members ON 1 FROM [CrunchCoSupplierDelivery] %FILTER [outcome].[H1].[outcome].&[InTransitLate]"},
 {"name":"Inventory quantity by expiry bucket","cube":"CrunchCoLotExpiry","chart":"columnChart",
  "mdx":"SELECT [Measures].[quantity] ON 0, NON EMPTY [expiry].[H1].[bucket].Members ON 1 FROM [CrunchCoLotExpiry]"},
 {"name":"Quantity that can no longer ship by family","cube":"CrunchCoLotExpiry","chart":"barChart",
  "mdx":"SELECT [Measures].[quantity] ON 0, NON EMPTY [product].[H1].[family].Members ON 1 FROM [CrunchCoLotExpiry] %FILTER [shippable].[H1].[shippable].&[NotShippable]"},
 {"name":"Late store orders by store","cube":"CrunchCoSalesOrderHealth","chart":"barChart",
  "mdx":"SELECT [Measures].[orders] ON 0, NON EMPTY [customer].[H1].[name].Members ON 1 FROM [CrunchCoSalesOrderHealth] %FILTER [state].[H1].[state].&[LateToShip]"},
 {"name":"Revenue by gift basket","cube":"SalesOrderLineCube","chart":"barChart",
  "mdx":"SELECT [Measures].[lineValue] ON 0, NON EMPTY [productCategory].[H1].[productName].Members ON 1 FROM [SalesOrderLineCube]"},
 {"name":"Warehouse humidity by day","cube":"CrunchCoWarehouseHumidity","chart":"lineChart",
  "mdx":"SELECT {[Measures].[maxRH],[Measures].[avgRH]} ON 0, NON EMPTY [observed].[H1].[day].Members ON 1 FROM [CrunchCoWarehouseHumidity]"},
 {"name":"Open SCO issues by KPI","cube":"IssueCube","chart":"pivot",
  "mdx":"SELECT [Measures].[%COUNT] ON 0, NON EMPTY [triggerObjectId].[H1].[triggerObjectId].Members ON 1 FROM [IssueCube] %FILTER [status].[H1].[status].&[open]"}
]
}

ClassMethod Install() As %Status
{
	set sc = $$$OK
	set specs = ##class(%DynamicAbstractObject).%FromJSON(##class(%Dictionary.CompiledXData).%OpenId($classname()_"||Pivots").Data)
	set dash = ..OpenOrNew("%DeepSee.Dashboard.Definition", ..#DASHBOARD_".dashboard")
	set dash.title = "CrunchCo - Warehouse Monday Morning"
	set dash.description = "Suppliers, expiring stock, humidity and store orders on one screen"
	set dash.snapTo = 1, dash.snapGrid = 1, dash.gridRows = 12, dash.gridCols = 12
	do dash.widgets.Clear()
	set iter = specs.%GetIterator()
	while iter.%GetNext(.i, .spec) {
		set pivot = ..OpenOrNew("%DeepSee.Dashboard.Pivot", spec.name_".pivot")
		set pivot.title = spec.name
		set pivot.cubeName = spec.cube
		set pivot.mdx = spec.mdx, pivot.userMDX = spec.mdx, pivot.manualMode = 1
		set pivot.autoExecute = 1
		set sc = pivot.%Save()
		quit:$$$ISERR(sc)
		set w = ##class(%DeepSee.Dashboard.Widget).%New()
		set w.name = "W"_(i+1), w.title = spec.name
		set w.type = "pivot"
		set w.subtype = spec.chart
		set w.dataSource = ..#FOLDER_"/"_spec.name_".pivot"
		set w.homeRowL = (i \ 3) * 4, w.homeColL = (i # 3) * 4
		set w.rowSpanL = 4, w.colSpanL = 4
		do dash.widgets.Insert(w)
	}
	quit:$$$ISERR(sc) sc
	quit dash.%Save()
}

ClassMethod OpenOrNew(class As %String, name As %String) As %RegisteredObject
{
	set full = ..#FOLDER_"/"_name
	set obj = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem(full, .sc)
	if '$isobject(obj) {
		set obj = $classmethod(class, "%New")
		set obj.name = $piece(name, ".", 1, *-1)
		set obj.folderName = ..#FOLDER
	}
	quit obj
}

}
