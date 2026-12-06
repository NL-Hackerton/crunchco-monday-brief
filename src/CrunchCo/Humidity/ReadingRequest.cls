/// One hourly weather value on its way from the weather source into SCO.
Class CrunchCo.Humidity.ReadingRequest Extends Ens.Request
{

Property locationId As %String(MAXLEN = 64);

Property observedAt As %TimeStamp;

Property relativeHumidity As %Numeric(SCALE = 1);

Property temperature As %Numeric(SCALE = 1);

Property precipitation As %Numeric(SCALE = 1);

Property source As %String(MAXLEN = 64);

Storage Default
{
<Data name="ReadingRequestDefaultData">
<Subscript>"ReadingRequest"</Subscript>
<Value name="1">
<Value>locationId</Value>
</Value>
<Value name="2">
<Value>observedAt</Value>
</Value>
<Value name="3">
<Value>relativeHumidity</Value>
</Value>
<Value name="4">
<Value>temperature</Value>
</Value>
<Value name="5">
<Value>precipitation</Value>
</Value>
<Value name="6">
<Value>source</Value>
</Value>
</Data>
<DefaultData>ReadingRequestDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
