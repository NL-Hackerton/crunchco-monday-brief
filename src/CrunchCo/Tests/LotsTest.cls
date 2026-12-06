/// Unit tests for the next-expiring-lot rule. Run with:
///   do ##class(CrunchCo.Tests.LotsTest).Run()
Class CrunchCo.Tests.LotsTest Extends %UnitTest.TestCase
{

/// PART004 has a lot expiring 2027-01-01, exactly 21 days after 2026-12-11:
/// it is the boundary case and counts as shippable.
Method TestBoundaryIsShippable()
{
	set r = ##class(CrunchCo.Lots).Next("PART004", "2026-12-11", 21)
	do $$$AssertTrue($isobject(r.lot), "a lot is returned")
	do $$$AssertEquals($piece(r.lot.expirationDate, " "), "2027-01-01", "the lot expiring on asOf+21 is picked")
	do $$$AssertEquals(r.lot.daysLeft, 21)
}

/// One day later the same lot is too close to expiry and is skipped.
Method TestOneDayLaterSkipsIt()
{
	set r = ##class(CrunchCo.Lots).Next("PART004", "2026-12-12", 21)
	do $$$AssertTrue($isobject(r.lot))
	do $$$AssertTrue($piece(r.lot.expirationDate, " ") ] "2027-01-01", "next lot expires after 2027-01-01")
	set found = 0, iter = r.skipped.%GetIterator()
	while iter.%GetNext(, .s) { set:$piece(s.expirationDate, " ")="2027-01-01" found = 1 }
	do $$$AssertTrue(found, "the 2027-01-01 lot is listed as skipped")
}

/// Expired lots are skipped with reason "expired" and never returned.
Method TestExpiredLotsAreSkipped()
{
	set r = ##class(CrunchCo.Lots).Next("PART004", "2026-12-11", 21)
	set expired = 0, iter = r.skipped.%GetIterator()
	while iter.%GetNext(, .s) { set:s.reason="expired" expired = expired + 1 }
	do $$$AssertTrue(expired > 0, "PART004 has at least one expired lot")
	do $$$AssertTrue(r.lot.daysLeft >= 21)
}

/// With minDays = 0 the oldest unexpired lot is returned.
Method TestMinDaysZero()
{
	set r = ##class(CrunchCo.Lots).Next("PART004", "2026-12-11", 0)
	do $$$AssertTrue(r.lot.daysLeft >= 0)
	do $$$AssertTrue(r.lot.daysLeft < 21, "a lot that the 21-day rule would skip")
}

Method TestUnknownItem()
{
	set r = ##class(CrunchCo.Lots).Next("NO-SUCH-ITEM", "2026-12-11", 21)
	do $$$AssertEquals(r.lot, "")
	do $$$AssertEquals(r.skipped.%Size(), 0)
}

Method TestBadDate()
{
	set r = ##class(CrunchCo.Lots).Next("PART004", "11/12/2026", 21)
	do $$$AssertNotEquals(r.error, "")
}

ClassMethod Run() As %Status
{
	// the test class is already compiled; the root only has to be a valid directory
	set ^UnitTestRoot = ##class(%File).NormalizeDirectory(##class(%File).GetDirectory(##class(%File).TempFilename("t")))
	quit ##class(%UnitTest.Manager).DebugRunTestCase("", $classname(), "/nodelete/noload", "")
}

}
