/// Data Integration pipeline step: upsert one reading (keyed by site + hour)
/// through the DTL, so re-polling the weather source never duplicates rows.
Class CrunchCo.Humidity.IngestProcess Extends Ens.BusinessProcessBPL [ ClassType = persistent, DependsOn = (CrunchCo.Humidity.ReadingDTL, CrunchCo.Humidity.ReadingRequest) ]
{

XData BPL [ XMLNamespace = "http://www.intersystems.com/bpl" ]
{
<process language='objectscript' request='CrunchCo.Humidity.ReadingRequest' height='2000' width='2000' >
<sequence xend='200' yend='400' >
<scope name='Transform and save reading' xpos='200' ypos='250' >
<code name='Upsert WeatherReading' xpos='200' ypos='350' >
<![CDATA[
 Set tTarget = ##class(CrunchCo.Data.WeatherReading).SiteTimeOpen(request.locationId, request.observedAt)
 If '$IsObject(tTarget) { Set tTarget = ##class(CrunchCo.Data.WeatherReading).%New() }
 Set status = ##class(CrunchCo.Humidity.ReadingDTL).Transform(request, .tTarget)
 If $$$ISOK(status) { Set status = tTarget.%Save() }
 If $$$ISERR(status) { Throw ##class(%Exception.StatusException).CreateFromStatus(status) }
]]>
</code>
<faulthandlers>
<catchall xpos='200' ypos='450' >
<code name='Log skipped reading' xpos='200' ypos='550' >
<![CDATA[
 Do ##class(Ens.Util.Log).LogError($classname(), "OnFailure", "Skipped reading "_request.observedAt_" - "_$System.Status.GetErrorText(..%Context.%LastError))
]]>
</code>
</catchall>
</faulthandlers>
</scope>
</sequence>
</process>
}

Storage Default
{
<Type>%Storage.Persistent</Type>
}

}
