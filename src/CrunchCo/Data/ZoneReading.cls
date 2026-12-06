/// Indoor humidity per warehouse zone (CrunchCo-built dataset served by the
/// weather container at /zones). Used to say which zone Sam should walk first.
Class CrunchCo.Data.ZoneReading Extends (%Persistent, %JSON.Adaptor)
{

Property zone As %String(MAXLEN = 32) [ Required ];

Property zoneName As %String(MAXLEN = 128);

Property observedAt As %TimeStamp [ Required ];

Property relativeHumidity As %Numeric(SCALE = 1);

Index ZoneTime On (zone, observedAt) [ Unique ];

Storage Default
{
<Data name="ZoneReadingDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>zone</Value>
</Value>
<Value name="3">
<Value>zoneName</Value>
</Value>
<Value name="4">
<Value>observedAt</Value>
</Value>
<Value name="5">
<Value>relativeHumidity</Value>
</Value>
</Data>
<DataLocation>^CrunchCo.Data.ZoneReadingD</DataLocation>
<DefaultData>ZoneReadingDefaultData</DefaultData>
<IdLocation>^CrunchCo.Data.ZoneReadingD</IdLocation>
<IndexLocation>^CrunchCo.Data.ZoneReadingI</IndexLocation>
<StreamLocation>^CrunchCo.Data.ZoneReadingS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
