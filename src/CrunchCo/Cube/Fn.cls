/// Source expressions used by the CrunchCo cubes. Every rule that depends on
/// "today" uses CrunchCo.Config asOf, so the cubes describe the contest snapshot
/// rather than the wall clock.
Class CrunchCo.Cube.Fn
{

/// Delivery outcome of a supply shipment, compared by calendar day with the
/// committed arrival (requested arrival when no commitment exists):
/// OnTime / Late for delivered shipments, InTransit / InTransitLate (ETA already
/// past the commitment) for shipments still on the road.
ClassMethod DeliveryOutcome(status As %String, committed As %String, requested As %String, actual As %String, eta As %String) As %String
{
	set promise = $select(committed'="":committed, 1:requested)
	quit:promise="" "Unknown"
	set promiseDay = $zdateh($piece(promise, " "), 3)
	if actual '= "" {
		quit $select($zdateh($piece(actual, " "), 3) > promiseDay:"Late", 1:"OnTime")
	}
	if $zconvert(status, "U") = "CANCELLED" quit "Cancelled"
	quit:eta="" "InTransit"
	quit $select($zdateh($piece(eta, " "), 3) > promiseDay:"InTransitLate", 1:"InTransit")
}

/// Days between the promised and the actual (or expected) arrival; positive = late.
ClassMethod DaysLate(committed As %String, requested As %String, actual As %String, eta As %String) As %Integer
{
	set promise = $select(committed'="":committed, 1:requested)
	set arrival = $select(actual'="":actual, 1:eta)
	quit:(promise="")||(arrival="") ""
	quit $zdateh($piece(arrival, " "), 3) - $zdateh($piece(promise, " "), 3)
}

/// Days from ship to arrival for delivered shipments.
ClassMethod LeadDays(shipped As %String, actual As %String) As %Integer
{
	quit:(shipped="")||(actual="") ""
	quit $zdateh($piece(actual, " "), 3) - $zdateh($piece(shipped, " "), 3)
}

/// Expiry bucket of an inventory lot relative to asOf.
ClassMethod ExpiryBucket(expirationDate As %String, quantity As %Numeric) As %String
{
	quit:+quantity<=0 "Empty"
	quit:expirationDate="" "NoExpiry"
	set days = ##class(CrunchCo.Config).DaysFromAsOf(expirationDate)
	set min = ##class(CrunchCo.Config).Get("minShelfDays")
	quit $select(days<0:"Expired", days<min:"TooSoonToShip", days<(2*min):"ShipFirst", 1:"Fresh")
}

/// "Shippable" when the lot still has minShelfDays of life left on asOf.
ClassMethod Shippable(expirationDate As %String, quantity As %Numeric) As %String
{
	set bucket = ..ExpiryBucket(expirationDate, quantity)
	quit $case(bucket, "Expired":"NotShippable", "TooSoonToShip":"NotShippable", "Empty":"Empty", :"Shippable")
}

/// Sales order state on asOf: LateToShip when it is not fully shipped and its
/// committed ship date has passed.
ClassMethod SalesOrderState(orderStatus As %String, committedShip As %String, requestedShip As %String) As %String
{
	set status = $zconvert(orderStatus, "U")
	quit:status="CLOSED" "Closed"
	quit:status="FULLSHIP" "Shipped"
	set promise = $select(committedShip'="":committedShip, 1:requestedShip)
	quit:promise="" "OnTrack"
	quit $select(##class(CrunchCo.Config).DaysFromAsOf(promise)<0:"LateToShip", 1:"OnTrack")
}

/// Position of a weather reading relative to asOf: Past, Next72h or Later.
ClassMethod WeatherWindow(observedAt As %String) As %String
{
	quit:observedAt="" "Unknown"
	set day = ##class(CrunchCo.Config).DaysFromAsOf(observedAt)
	quit $select(day<0:"Past", day<3:"Next72h", 1:"Later")
}

ClassMethod HumidityBand(rh As %Numeric) As %String
{
	quit:rh="" "Unknown"
	set watch = ##class(CrunchCo.Config).Get("humidityWatch")
	set warn = ##class(CrunchCo.Config).Get("humidityWarn")
	quit $select(rh>=warn:"Wet", rh>=watch:"Damp", rh>=50:"Normal", 1:"Dry")
}

ClassMethod ProductName(productId As %String) As %String
{
	quit:productId="" "Unknown"
	&sql(SELECT name INTO :name FROM SC_Data.Product WHERE uid = :productId)
	quit $select(SQLCODE=0:name, 1:productId)
}

ClassMethod ProductFamily(productId As %String) As %String
{
	quit:productId="" "Unknown"
	&sql(SELECT productFamily INTO :family FROM SC_Data.Product WHERE uid = :productId)
	quit $select(SQLCODE=0:family, 1:"Unknown")
}

ClassMethod SupplierName(supplierId As %String) As %String
{
	quit:supplierId="" "Unknown"
	&sql(SELECT name INTO :name FROM SC_Data.Supplier WHERE uid = :supplierId)
	quit $select(SQLCODE=0:name, 1:supplierId)
}

}
