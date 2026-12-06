/// Ask the alert process to re-evaluate the humidity KPI for a site.
Class CrunchCo.Humidity.AlertRequest Extends Ens.Request
{

Property locationId As %String(MAXLEN = 64);

Property readings As %Integer;

Storage Default
{
<Data name="AlertRequestDefaultData">
<Subscript>"AlertRequest"</Subscript>
<Value name="1">
<Value>locationId</Value>
</Value>
<Value name="2">
<Value>readings</Value>
</Value>
</Data>
<DefaultData>AlertRequestDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
