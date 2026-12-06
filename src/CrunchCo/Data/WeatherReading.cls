/// One hourly outdoor weather observation or forecast for a site, written by the
/// humidity Data Integration pipeline (CrunchCo.Humidity.IngestProcess).
Class CrunchCo.Data.WeatherReading Extends (%Persistent, %JSON.Adaptor)
{

/// SCO location the reading belongs to (SC.Data.Location uid).
Property locationId As %String(MAXLEN = 64) [ Required ];

/// Local time of the reading, "YYYY-MM-DD hh:mm:ss".
Property observedAt As %TimeStamp [ Required ];

Property relativeHumidity As %Numeric(SCALE = 1);

Property temperature As %Numeric(SCALE = 1);

Property precipitation As %Numeric(SCALE = 1);

/// Where the value came from (open-meteo, crunchco-weather-mock, ...).
Property source As %String(MAXLEN = 64);

Property ingestedAt As %TimeStamp [ InitialExpression = {$zdatetime($horolog, 3)} ];

Index SiteTime On (locationId, observedAt) [ Unique ];

Storage Default
{
<Data name="WeatherReadingDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>locationId</Value>
</Value>
<Value name="3">
<Value>observedAt</Value>
</Value>
<Value name="4">
<Value>relativeHumidity</Value>
</Value>
<Value name="5">
<Value>temperature</Value>
</Value>
<Value name="6">
<Value>precipitation</Value>
</Value>
<Value name="7">
<Value>source</Value>
</Value>
<Value name="8">
<Value>ingestedAt</Value>
</Value>
</Data>
<DataLocation>^CrunchCo.Data.WeatherReadingD</DataLocation>
<DefaultData>WeatherReadingDefaultData</DefaultData>
<IdLocation>^CrunchCo.Data.WeatherReadingD</IdLocation>
<IndexLocation>^CrunchCo.Data.WeatherReadingI</IndexLocation>
<StreamLocation>^CrunchCo.Data.WeatherReadingS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
