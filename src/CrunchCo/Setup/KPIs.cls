/// Business KPI definitions for the four contest tasks. They are written through
/// SCO's own KPI API implementation (the class behind /api/SC/scbi/v1/kpi/definitions),
/// so they show up in SCO exactly as if they had been created in its UI.
/// Descriptions stay under 128 characters: longer ones stop SCO from raising issues.
Class CrunchCo.Setup.KPIs
{

XData Definitions [ MimeType = application/json ]
{
[
  {
    "name": "CrunchCoSupplierOnTime",
    "label": "Supplier on-time delivery %",
    "description": "Share of delivered supply shipments that arrived on or before the committed day",
    "type": "DeepSee", "baseObject": "SupplyShipment", "status": "Active",
    "issueKpi": false, "watchingThreshold": 80, "warningThreshold": 65,
    "deepseeKpiSpec": {
      "cube": "CrunchCoSupplierDelivery", "kpiMeasure": "shipments", "valueType": "percentage",
      "kpiConditions": ["[outcome].[H1].[outcome].&[OnTime]"],
      "baseConditions": ["[delivered].[H1].[delivered].&[Yes]"],
      "kpiDimensions": [{"name": "supplier", "label": "Supplier", "cubeDimension": "[supplier].[H1].[name]"}]
    }
  },
  {
    "name": "CrunchCoInboundAtRisk",
    "label": "Inbound shipments running late",
    "description": "Supply shipments still in transit whose ETA is already past the committed arrival day",
    "type": "DeepSee", "baseObject": "SupplyShipment", "status": "Active",
    "issueKpi": true, "defaultIssueSeverity": 2, "watchingThreshold": 1, "warningThreshold": 10,
    "deepseeKpiSpec": {
      "cube": "CrunchCoSupplierDelivery", "kpiMeasure": "shipments", "valueType": "raw",
      "kpiConditions": ["[outcome].[H1].[outcome].&[InTransitLate]"],
      "kpiDimensions": [{"name": "supplier", "label": "Supplier", "cubeDimension": "[supplier].[H1].[name]"}]
    }
  },
  {
    "name": "CrunchCoExpiringInventoryPct",
    "label": "Expiring inventory %",
    "description": "Share of warehouse quantity that is expired or expires within the minimum shelf life",
    "type": "DeepSee", "baseObject": "ProductInventory", "status": "Active",
    "issueKpi": false, "watchingThreshold": 20, "warningThreshold": 40,
    "deepseeKpiSpec": {
      "cube": "CrunchCoLotExpiry", "kpiMeasure": "quantity", "valueType": "percentage",
      "kpiConditions": ["[shippable].[H1].[shippable].&[NotShippable]"],
      "baseConditions": [],
      "kpiDimensions": [{"name": "family", "label": "Family", "cubeDimension": "[product].[H1].[family]"}]
    }
  },
  {
    "name": "CrunchCoLotsTooSoonToShip",
    "label": "Lots too close to expiry to ship",
    "description": "Lots in stock that are expired or expire before the minimum shelf life after today",
    "type": "DeepSee", "baseObject": "ProductInventory", "status": "Active",
    "issueKpi": true, "defaultIssueSeverity": 2, "watchingThreshold": 1, "warningThreshold": 20,
    "deepseeKpiSpec": {
      "cube": "CrunchCoLotExpiry", "kpiMeasure": "lots", "valueType": "raw",
      "kpiConditions": ["[shippable].[H1].[shippable].&[NotShippable]"],
      "kpiDimensions": [{"name": "item", "label": "Item", "cubeDimension": "[product].[H1].[name]"}]
    }
  },
  {
    "name": "CrunchCoLateSalesOrders",
    "label": "Late store orders",
    "description": "Store orders not fully shipped whose committed ship date has passed",
    "type": "DeepSee", "baseObject": "SalesOrder", "status": "Active",
    "issueKpi": false, "watchingThreshold": 10, "warningThreshold": 50,
    "deepseeKpiSpec": {
      "cube": "CrunchCoSalesOrderHealth", "kpiMeasure": "orders", "valueType": "raw",
      "kpiConditions": ["[state].[H1].[state].&[LateToShip]"],
      "kpiDimensions": [{"name": "store", "label": "Store", "cubeDimension": "[customer].[H1].[name]"}]
    }
  },
  {
    "name": "CrunchCoRevenueByProduct",
    "label": "Revenue by gift basket",
    "description": "Total sales order line value by product",
    "type": "DeepSee", "baseObject": "SalesOrderLine", "status": "Active",
    "issueKpi": false,
    "deepseeKpiSpec": {
      "cube": "SalesOrderLineCube", "kpiMeasure": "lineValue", "valueType": "raw",
      "kpiDimensions": [{"name": "product", "label": "Product", "cubeDimension": "[productCategory].[H1].[productName]"}]
    }
  },
  {
    "name": "CrunchCoHumidityPeak72h",
    "label": "Peak outdoor humidity next 72h",
    "description": "Highest hourly relative humidity at the warehouse in the next 72 hours",
    "type": "DeepSee", "baseObject": "Location", "status": "Active",
    "issueKpi": false, "watchingThreshold": 75, "warningThreshold": 85,
    "deepseeKpiSpec": {
      "cube": "CrunchCoWarehouseHumidity", "kpiMeasure": "maxRH", "valueType": "raw",
      "kpiConditions": ["[window].[H1].[window].&[Next72h]"],
      "kpiDimensions": [{"name": "day", "label": "Day", "cubeDimension": "[observed].[H1].[day]"}]
    }
  }
]
}

/// Create or replace every CrunchCo KPI. Returns the number written.
ClassMethod Install(Output count As %Integer) As %Status
{
	set count = 0, sc = $$$OK
	try {
		// the SCO implementation reads %request and writes status codes to %response
		new %request, %response
		set %request = ##class(%CSP.Request).%New()
		set %response = ##class(%CSP.Response).%New()
		set defs = ..Definitions()
		set iter = defs.%GetIterator()
		while iter.%GetNext(.i, .def) {
			// replace any earlier version (a 404 for a missing KPI is fine)
			do ##class(SC.Core.API.KPI.KpiApiImpl).DeleteKpiDefinition(def.name)
			do ##class(SC.Core.API.KPI.KpiApiImpl).CreateKpiDefinition(def)
			if ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiIdByName(def.name) < 0 {
				set sc = $$$ERROR($$$GeneralError, "KPI "_def.name_" was not created")
				quit
			}
			set count = count + 1
		}
	} catch ex {
		set sc = ex.AsStatus()
	}
	quit sc
}

ClassMethod Definitions() As %DynamicArray
{
	set xdata = ##class(%Dictionary.CompiledXData).%OpenId($classname()_"||Definitions")
	quit ##class(%DynamicAbstractObject).%FromJSON(xdata.Data)
}

/// Current value of a KPI (optionally expanded by one of its dimensions), read
/// through SCO's KPI value API implementation.
ClassMethod Value(name As %String, expand As %String = "") As %DynamicObject
{
	new %request, %response
	set %request = ##class(%CSP.Request).%New()
	set %response = ##class(%CSP.Response).%New()
	set:expand'="" %request.Data("expandDimension", 1) = expand
	quit ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiValue(name)
}

}
