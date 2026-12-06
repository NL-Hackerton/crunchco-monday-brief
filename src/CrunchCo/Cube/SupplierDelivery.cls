/// Analytics Cube for Task 1: on-time delivery by supplier, built on the SCO
/// supply shipments (SC.Data.SupplyShipment) and their committed arrival dates.
Class CrunchCo.Cube.SupplierDelivery Extends %DeepSee.CubeDefinition [ DependsOn = (SC.Data.SupplyShipment, CrunchCo.Cube.Fn) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="CrunchCoSupplierDelivery" displayName="CrunchCo Supplier Delivery"
 description="Supply shipments by supplier with on-time outcome"
 sourceClass="SC.Data.SupplyShipment" countMeasureName="shipments" defaultListing="Shipments">
  <dimension name="supplier" displayName="Supplier" hasAll="false">
    <hierarchy name="H1">
      <level name="name" displayName="Supplier" sourceExpression="##class(CrunchCo.Cube.Fn).SupplierName(%source.supplierId)"/>
    </hierarchy>
  </dimension>
  <dimension name="outcome" displayName="Delivery outcome" hasAll="false">
    <hierarchy name="H1">
      <level name="outcome" displayName="Outcome" sourceExpression="##class(CrunchCo.Cube.Fn).DeliveryOutcome(%source.status,%source.committedTimeOfArrival,%source.requestedTimeOfArrival,%source.actualTimeOfArrival,%source.estimatedTimeOfArrival)"/>
    </hierarchy>
  </dimension>
  <dimension name="delivered" displayName="Delivered" hasAll="false">
    <hierarchy name="H1">
      <level name="delivered" displayName="Delivered" sourceExpression="$select(%source.actualTimeOfArrival'=&quot;&quot;:&quot;Yes&quot;,1:&quot;No&quot;)"/>
    </hierarchy>
  </dimension>
  <dimension name="carrier" displayName="Carrier" hasAll="false">
    <hierarchy name="H1">
      <level name="carrier" displayName="Carrier" sourceExpression="##class(SC.Core.Util.CubeUtil).getCarrierName(%source.carrierId)" nullReplacement="Unknown"/>
    </hierarchy>
  </dimension>
  <dimension name="promised" displayName="Promised arrival" sourceProperty="committedTimeOfArrival" type="time" hasAll="false">
    <hierarchy name="H1">
      <level name="month" displayName="Month" timeFunction="MonthYear"/>
      <level name="week" displayName="Week" timeFunction="WeekYear"/>
      <level name="day" displayName="Day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>
  <measure name="onTime" displayName="On-time (1/0)" sourceExpression="$case(##class(CrunchCo.Cube.Fn).DeliveryOutcome(%source.status,%source.committedTimeOfArrival,%source.requestedTimeOfArrival,%source.actualTimeOfArrival,%source.estimatedTimeOfArrival),&quot;OnTime&quot;:1,&quot;Late&quot;:0,:&quot;&quot;)" aggregate="AVG" type="number" formatString="#.##%"/>
  <measure name="daysLate" displayName="Days late" sourceExpression="##class(CrunchCo.Cube.Fn).DaysLate(%source.committedTimeOfArrival,%source.requestedTimeOfArrival,%source.actualTimeOfArrival,%source.estimatedTimeOfArrival)" aggregate="AVG" type="number" formatString="#.#"/>
  <measure name="maxDaysLate" displayName="Worst days late" sourceExpression="##class(CrunchCo.Cube.Fn).DaysLate(%source.committedTimeOfArrival,%source.requestedTimeOfArrival,%source.actualTimeOfArrival,%source.estimatedTimeOfArrival)" aggregate="MAX" type="number"/>
  <measure name="leadDays" displayName="Lead time (days)" sourceExpression="##class(CrunchCo.Cube.Fn).LeadDays(%source.actualShipDate,%source.actualTimeOfArrival)" aggregate="AVG" type="number" formatString="#.#"/>
  <listing name="Shipments" fieldList="uid,supplierId,status,actualShipDate,committedTimeOfArrival,estimatedTimeOfArrival,actualTimeOfArrival"/>
</cube>
}

}
