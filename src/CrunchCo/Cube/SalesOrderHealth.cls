/// Analytics Cube for Task 4: store orders that should have shipped by the snapshot date.
Class CrunchCo.Cube.SalesOrderHealth Extends %DeepSee.CubeDefinition [ DependsOn = (SC.Data.SalesOrder, CrunchCo.Cube.Fn) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="CrunchCoSalesOrderHealth" displayName="CrunchCo Sales Order Health"
 description="Store orders by shipping state relative to the snapshot date"
 sourceClass="SC.Data.SalesOrder" countMeasureName="orders" defaultListing="Orders">
  <dimension name="state" displayName="State" hasAll="false">
    <hierarchy name="H1">
      <level name="state" displayName="State" sourceExpression="##class(CrunchCo.Cube.Fn).SalesOrderState(%source.orderStatus,%source.committedShipDate,%source.requestedShipDate)"/>
    </hierarchy>
  </dimension>
  <dimension name="customer" displayName="Store" hasAll="false">
    <hierarchy name="H1">
      <level name="name" displayName="Store" sourceExpression="##class(SC.Core.Util.CubeUtil).getCustomerName(%source.customerId)" nullReplacement="Unknown"/>
    </hierarchy>
  </dimension>
  <dimension name="committedShip" displayName="Committed ship" sourceProperty="committedShipDate" type="time" hasAll="false">
    <hierarchy name="H1">
      <level name="week" displayName="Week" timeFunction="WeekYear"/>
      <level name="day" displayName="Day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>
  <measure name="orderValue" displayName="Order value" sourceProperty="orderValue" aggregate="SUM" type="number" formatString="$#,#"/>
  <listing name="Orders" fieldList="uid,customerId,orderStatus,committedShipDate,committedDeliveryDate,orderValue"/>
</cube>
}

}
