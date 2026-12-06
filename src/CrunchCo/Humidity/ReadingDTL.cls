/// Data Integration mapping: weather source fields onto the CrunchCo weather record.
Class CrunchCo.Humidity.ReadingDTL Extends Ens.DataTransformDTL [ DependsOn = (CrunchCo.Humidity.ReadingRequest, CrunchCo.Data.WeatherReading) ]
{

Parameter IGNOREMISSINGSOURCE = 1;

Parameter REPORTERRORS = 1;

XData DTL [ XMLNamespace = "http://www.intersystems.com/dtl" ]
{
<transform sourceClass='CrunchCo.Humidity.ReadingRequest' targetClass='CrunchCo.Data.WeatherReading' create='existing' language='objectscript' >
<assign value='source.locationId' property='target.locationId' action='set' />
<assign value='source.observedAt' property='target.observedAt' action='set' />
<assign value='source.relativeHumidity' property='target.relativeHumidity' action='set' />
<assign value='source.temperature' property='target.temperature' action='set' />
<assign value='source.precipitation' property='target.precipitation' action='set' />
<assign value='source.source' property='target.source' action='set' />
<assign value='$zdatetime($horolog,3)' property='target.ingestedAt' action='set' />
</transform>
}

}
