/// Evaluates SCO Business KPI definitions with MDX: reads the definition stored by
/// SCO (cube, measure, conditions, thresholds) and runs it against its cube.
/// Percentages are computed with one decimal from the raw numerator and
/// denominator, and a zero denominator yields null instead of an error.
Class CrunchCo.KPI
{

/// {name, label, value, watch, warn, state, rows:[{label,value,raw,base}]}
ClassMethod Eval(name As %String, expand As %String = "") As %DynamicObject
{
	set def = ##class(SC.Core.API.KPI.KpiApiImpl).GetKpiDefinitionByName(name)
	quit:'$isobject(def) {"name":(name), "error":"KPI not defined"}
	set spec = def.deepseeKpiSpec
	set out = {"name":(name), "label":(def.label), "watch":(def.watchingThreshold), "warn":(def.warningThreshold), "valueType":(spec.valueType), "rows":[]}
	set axis = ""
	if expand '= "" {
		for i=1:1:spec.kpiDimensions.Count() {
			set d = spec.kpiDimensions.GetAt(i)
			set:d.name=expand axis = d.cubeDimension
		}
	}
	set kpiFilter = "", baseFilter = ""
	for i=1:1:spec.baseConditions.Count() { set baseFilter = baseFilter_" %FILTER "_spec.baseConditions.GetAt(i) }
	for i=1:1:spec.kpiConditions.Count() { set kpiFilter = kpiFilter_" %FILTER "_spec.kpiConditions.GetAt(i) }
	set measure = spec.kpiMeasure
	set:measure'["[" measure = "[Measures].["_measure_"]"
	do ..Run(spec.cube, measure, axis, kpiFilter_baseFilter, .num)
	set pct = (spec.valueType = "percentage")
	do:pct ..Run(spec.cube, measure, axis, baseFilter, .den)
	set key = ""
	for {
		set key = $order(num(key))
		quit:key=""
		set raw = +num(key)
		if pct {
			set base = +$get(den(key))
			set value = $select(base=0:"", 1:$fnumber(raw * 100 / base, "", 1))
			set row = {"label":(key), "value":(value), "raw":(raw), "base":(base)}
		} else {
			set row = {"label":(key), "value":(raw)}
		}
		if key = "*" {
			set out.value = row.value
			set:pct out.raw = raw, out.base = base
		} else {
			do out.rows.%Push(row)
		}
	}
	if axis = "" { set out.state = ..State(out.value, def.watchingThreshold, def.warningThreshold) }
	quit out
}

/// ok / watching / warning; direction follows the thresholds (warn below watch = lower is worse).
ClassMethod State(value, watch, warn) As %String
{
	quit:(value="")||(watch="")||(warn="") "none"
	if warn < watch {
		quit $select(value<=warn:"warning", value<=watch:"watching", 1:"ok")
	}
	quit $select(value>=warn:"warning", value>=watch:"watching", 1:"ok")
}

/// Runs one MDX query; result(label) = value, or result("*") without an axis.
ClassMethod Run(cube As %String, measure As %String, axis As %String, filter As %String, Output result) [ Internal ]
{
	kill result
	set mdx = "SELECT "_measure_" ON 0"_$select(axis'="":", NON EMPTY "_axis_".Members ON 1", 1:"")_" FROM ["_cube_"]"_filter
	set rs = ##class(%DeepSee.ResultSet).%ExecuteDirect(mdx, , .sc)
	quit:$$$ISERR(sc)
	if axis = "" {
		set result("*") = rs.%GetOrdinalValue(1)
		quit
	}
	for r=1:1:rs.%GetRowCount() {
		kill names
		do rs.%GetOrdinalLabel(.names, 2, r)
		set result($get(names(1), r)) = rs.%GetOrdinalValue(1, r)
	}
}

}
