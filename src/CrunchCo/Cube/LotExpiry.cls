/// Analytics Cube for Tasks 2 and 4: warehouse inventory lots by expiry bucket.
Class CrunchCo.Cube.LotExpiry Extends %DeepSee.CubeDefinition [ DependsOn = (SC.Data.ProductInventory, CrunchCo.Cube.Fn) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="CrunchCoLotExpiry" displayName="CrunchCo Lot Expiry"
 description="Inventory lots by expiry bucket relative to the snapshot date"
 sourceClass="SC.Data.ProductInventory" countMeasureName="lots" defaultListing="Lots">
  <dimension name="expiry" displayName="Expiry bucket" hasAll="false">
    <hierarchy name="H1">
      <level name="bucket" displayName="Bucket" sourceExpression="##class(CrunchCo.Cube.Fn).ExpiryBucket(%source.expirationDate,%source.quantity)"/>
    </hierarchy>
  </dimension>
  <dimension name="shippable" displayName="Shippable" hasAll="false">
    <hierarchy name="H1">
      <level name="shippable" displayName="Shippable" sourceExpression="##class(CrunchCo.Cube.Fn).Shippable(%source.expirationDate,%source.quantity)"/>
    </hierarchy>
  </dimension>
  <dimension name="product" displayName="Item" hasAll="false">
    <hierarchy name="H1">
      <level name="family" displayName="Family" sourceExpression="##class(CrunchCo.Cube.Fn).ProductFamily(%source.productId)"/>
      <level name="name" displayName="Item" sourceExpression="##class(CrunchCo.Cube.Fn).ProductName(%source.productId)"/>
    </hierarchy>
  </dimension>
  <dimension name="site" displayName="Site" hasAll="false">
    <hierarchy name="H1">
      <level name="site" displayName="Site" sourceProperty="siteLocationId"/>
    </hierarchy>
  </dimension>
  <dimension name="expires" displayName="Expires" sourceProperty="expirationDate" type="time" hasAll="false">
    <hierarchy name="H1">
      <level name="month" displayName="Month" timeFunction="MonthYear"/>
      <level name="day" displayName="Day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>
  <measure name="quantity" displayName="Quantity" sourceProperty="quantity" aggregate="SUM" type="number"/>
  <listing name="Lots" fieldList="uid,productId,siteLocationId,quantity,expirationDate"/>
</cube>
}

}
