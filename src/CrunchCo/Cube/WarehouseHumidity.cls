/// Analytics Cube for Task 3: outdoor humidity at the warehouse, as ingested by
/// the humidity Data Integration pipeline.
Class CrunchCo.Cube.WarehouseHumidity Extends %DeepSee.CubeDefinition [ DependsOn = (CrunchCo.Data.WeatherReading, CrunchCo.Cube.Fn) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="CrunchCoWarehouseHumidity" displayName="CrunchCo Warehouse Humidity"
 description="Hourly relative humidity at the warehouse"
 sourceClass="CrunchCo.Data.WeatherReading" countMeasureName="hours" defaultListing="Readings">
  <dimension name="window" displayName="Window" hasAll="false">
    <hierarchy name="H1">
      <level name="window" displayName="Window" sourceExpression="##class(CrunchCo.Cube.Fn).WeatherWindow(%source.observedAt)"/>
    </hierarchy>
  </dimension>
  <dimension name="band" displayName="Humidity band" hasAll="false">
    <hierarchy name="H1">
      <level name="band" displayName="Band" sourceExpression="##class(CrunchCo.Cube.Fn).HumidityBand(%source.relativeHumidity)"/>
    </hierarchy>
  </dimension>
  <dimension name="site" displayName="Site" hasAll="false">
    <hierarchy name="H1">
      <level name="site" displayName="Site" sourceProperty="locationId"/>
    </hierarchy>
  </dimension>
  <dimension name="observed" displayName="Observed" sourceProperty="observedAt" type="time" hasAll="false">
    <hierarchy name="H1">
      <level name="day" displayName="Day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>
  <measure name="maxRH" displayName="Peak RH %" sourceProperty="relativeHumidity" aggregate="MAX" type="number"/>
  <measure name="avgRH" displayName="Average RH %" sourceProperty="relativeHumidity" aggregate="AVG" type="number" formatString="#.#"/>
  <listing name="Readings" fieldList="locationId,observedAt,relativeHumidity,temperature,precipitation,source"/>
</cube>
}

}
