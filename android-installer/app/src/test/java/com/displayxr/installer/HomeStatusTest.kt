package com.displayxr.installer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The status JSON -> Home facts mapping. The rule under test throughout: missing data is
 * "not known yet", never "No" — the dashboard must never claim 2D it did not see.
 */
class HomeStatusTest {

    private object ABSENT

    private fun session(
        pkg: String,
        display3d: Any? = true,
        tracking: Any? = true,
        visible: Any? = true,
        age: Long = 1000,
        mode: Int = 1,
        focused: Any? = ABSENT,
    ): String {
        fun v(x: Any?) = when (x) {
            null -> "null"
            is String -> "\"$x\""
            else -> x.toString()
        }
        return """{"package":"$pkg","pid":9043,"deployment":"in_process","mode_index":$mode,""" +
            """"display_3d":${v(display3d)},"tracking":${v(tracking)},"visible":${v(visible)},"age_ms":$age""" +
            (if (focused === ABSENT) "" else ""","focused":${v(focused)}""") + "}"
    }

    private fun status(sessions: String?, extra: String = ""): String = buildString {
        append("""{"schema":1,"generated_ms":1796290000000,"runtime":{"version":"2.73.0","version_code":2073000}""")
        append(""","cnsdk_loader":null,"satellites":[]""")
        if (sessions != null) append(""","sessions":$sessions""")
        append(extra)
        append("}")
    }

    private fun facts(json: String, reboot: Boolean = false, services: Boolean = false) =
        HomeStatus.facts(StatusProbe.Ok(RuntimeStatusParser.parse(json)), reboot, services)

    @Test
    fun `absent sessions key - older runtime - is not known yet, never off`() {
        val f = facts(status(null))
        assertEquals(Fact.UNKNOWN, f.threeDOn)
        assertEquals(Fact.UNKNOWN, f.seesYou)
        assertEquals(Verdict.UNKNOWN, f.verdict)
        assertEquals(StatusHint.UPDATE_RUNTIME, f.hint)
        assertNull(RuntimeStatusParser.parse(status(null)).sessions)
    }

    @Test
    fun `explicit null sessions is treated as absent`() {
        assertNull(RuntimeStatusParser.parse(status("null")).sessions)
    }

    @Test
    fun `empty sessions - nothing running - is not known yet`() {
        val f = facts(status("[]"))
        assertEquals(Fact.UNKNOWN, f.threeDOn)
        assertEquals(Fact.UNKNOWN, f.seesYou)
        assertEquals(Verdict.UNKNOWN, f.verdict)
        assertEquals(StatusHint.OPEN_A_3D_APP, f.hint)
    }

    @Test
    fun `a visible 2D session only - 3D is off`() {
        val f = facts(status("[${session("a.b", display3d = false, mode = 0, tracking = null)}]"))
        assertEquals(Fact.NO, f.threeDOn)
        assertEquals(Fact.UNKNOWN, f.seesYou)
        assertEquals(Verdict.OFF, f.verdict)
        assertEquals(StatusHint.NONE, f.hint)
    }

    @Test
    fun `3D with tracking true, false and null`() {
        val t = facts(status("[${session("a.b", tracking = true)}]"))
        assertEquals(Fact.YES, t.threeDOn)
        assertEquals(Fact.YES, t.seesYou)
        assertEquals(Verdict.WORKING, t.verdict)

        val fl = facts(status("[${session("a.b", tracking = false)}]"))
        assertEquals(Fact.YES, fl.threeDOn)
        assertEquals(Fact.NO, fl.seesYou)

        val n = facts(status("[${session("a.b", tracking = null)}]"))
        assertEquals(Fact.YES, n.threeDOn)
        assertEquals(Fact.UNKNOWN, n.seesYou)
    }

    @Test
    fun `invisible sessions are ignored, in 3D and in 2D`() {
        val hidden3d = facts(status("[${session("a.b", visible = false)}]"))
        assertEquals(Fact.UNKNOWN, hidden3d.threeDOn)
        assertEquals(Fact.UNKNOWN, hidden3d.seesYou)
        assertEquals(StatusHint.OPEN_A_3D_APP, hidden3d.hint)

        val hidden2d = facts(status("[${session("a.b", visible = false, display3d = false)}]"))
        assertEquals(Fact.UNKNOWN, hidden2d.threeDOn)
        assertEquals(Verdict.UNKNOWN, hidden2d.verdict)
    }

    @Test
    fun `several visible 3D sessions - the most recent report wins`() {
        val json = status(
            "[${session("old.app", tracking = true, age = 9000)}," +
                "${session("new.app", tracking = false, age = 40)}," +
                "${session("mid.app", tracking = null, age = 500)}]"
        )
        val f = facts(json)
        assertEquals("new.app", f.picked?.packageName)
        assertEquals(Fact.NO, f.seesYou)
    }

    @Test
    fun `a 3D session beats a 2D one`() {
        val f = facts(status("[${session("flat", display3d = false, age = 1)},${session("deep", age = 5000)}]"))
        assertEquals(Fact.YES, f.threeDOn)
        assertEquals("deep", f.picked?.packageName)
    }

    @Test
    fun `missing display_3d is not known, not 2D`() {
        val f = facts("""{"schema":1,"sessions":[{"package":"a.b","visible":true}]}""")
        assertEquals(Fact.UNKNOWN, f.threeDOn)
        assertEquals(Verdict.UNKNOWN, f.verdict)
    }

    @Test
    fun `unknown fields and wrong types are ignored`() {
        val json = """{"schema":7,"future":{"x":1},"sessions":[{"package":"a.b","display_3d":"yes",""" +
            """"visible":true,"tracking":1,"new_field":[1,2]}, 42, "junk"]}"""
        val s = RuntimeStatusParser.parse(json)
        assertEquals(7, s.schema)
        assertEquals(1, s.sessions!!.size)
        assertNull(s.sessions!![0].display3d)
        assertNull(s.sessions!![0].tracking)
        assertEquals(Fact.UNKNOWN, facts(json).threeDOn)
    }

    @Test
    fun `a pending reboot - restart needed, 3D on after restart`() {
        val f = facts(status("[${session("a.b")}]"), reboot = true)
        assertEquals(Verdict.RESTART_NEEDED, f.verdict)
        assertEquals(Fact.AFTER_RESTART, f.threeDOn)
        assertEquals(Fact.YES, f.seesYou)
    }

    @Test
    fun `recognised - self-test pass, else the display services, else not known`() {
        val pass = status("[]", ""","last_selftest":{"at_ms":1,"verdict":"PASS"}""")
        assertEquals(Fact.YES, facts(pass).recognised)
        assertEquals(Fact.YES, facts(status("[]"), services = true).recognised)
        assertEquals(Fact.UNKNOWN, facts(status("[]")).recognised)
        val fail = status("[]", ""","last_selftest":{"at_ms":1,"verdict":"FAIL"}""")
        assertEquals(Fact.UNKNOWN, facts(fail).recognised)
    }

    @Test
    fun `no reply from the provider - everything not known, with the reason`() {
        for ((probe, hint) in listOf(
            StatusProbe.NotInstalled to StatusHint.RUNTIME_NOT_INSTALLED,
            StatusProbe.NeverOpened to StatusHint.OPEN_RUNTIME_ONCE,
            StatusProbe.Refused to StatusHint.REFUSED,
            StatusProbe.Failed("x") to StatusHint.UNREADABLE,
            StatusProbe.NotChecked to StatusHint.NONE,
        )) {
            val f = HomeStatus.facts(probe, rebootPending = false, displayServicesPresent = false)
            assertEquals(Fact.UNKNOWN, f.threeDOn)
            assertEquals(Fact.UNKNOWN, f.seesYou)
            assertEquals(Verdict.UNKNOWN, f.verdict)
            assertEquals(hint, f.hint)
        }
    }

    @Test(expected = IllegalArgumentException::class)
    fun `a reply that is not JSON is an error, not a status`() {
        RuntimeStatusParser.parse("not json")
    }

    @Test
    fun `the spec example parses`() {
        val json = """{"schema":1,"generated_ms":1796290000000,"runtime":{"version":"2.73.0","version_code":2073000},""" +
            """"cnsdk_loader":{"version":"0.10.104","build":"0.10.104+223.6cfab43","min_services":"0.10.104"},""" +
            """"android":{"service_running":true,"battery_unrestricted":true,"overlay_allowed":true,""" +
            """"camera_granted":true,"notifications_allowed":true},""" +
            """"satellites":[{"slot":0,"package":"com.displayxr.model_viewer_vk_android"}],""" +
            """"sessions":[{"package":"com.displayxr.model_viewer_vk_android","pid":9043,""" +
            """"deployment":"in_process","mode_index":1,"display_3d":true,"tracking":true,"visible":true,"age_ms":3244}],""" +
            """"last_selftest":{"at_ms":1796289000000,"verdict":"PASS"}}"""
        val s = RuntimeStatusParser.parse(json)
        assertEquals("2.73.0", s.runtimeVersion)
        assertEquals("PASS", s.selftestVerdict)
        val f = facts(json)
        assertEquals(Verdict.WORKING, f.verdict)
        assertTrue(f.recognised == Fact.YES && f.threeDOn == Fact.YES && f.seesYou == Fact.YES)
    }

    @Test
    fun `focused session wins over a more recent visible one`() {
        val f = facts(status("[${session("front", display3d = false, mode = 0, age = 5000, focused = true)}," +
            "${session("back", age = 10, focused = false)}]"))
        assertEquals(Fact.NO, f.threeDOn)
        assertEquals(Verdict.OFF, f.verdict)
    }

    @Test
    fun `focused 3D session is the one Home describes`() {
        val f = facts(status("[${session("front", tracking = false, age = 5000, focused = true)}," +
            "${session("back", display3d = false, mode = 0, age = 10, focused = false)}]"))
        assertEquals(Fact.YES, f.threeDOn)
        assertEquals(Fact.NO, f.seesYou)
    }

    @Test
    fun `no focused session - dashboard in front - falls back to visible heuristic`() {
        val f = facts(status("[${session("a.b", age = 10, focused = false)}]"))
        assertEquals(Fact.YES, f.threeDOn)
    }

    @Test
    fun `focused session with unknown mode is not known yet, never off`() {
        val f = facts(status("[${session("a.b", display3d = null, focused = true)}]"))
        assertEquals(Fact.UNKNOWN, f.threeDOn)
    }

    @Test
    fun `several focused sessions - the most recent report wins, whatever the order`() {
        // A runtime that reports focused:true for every visible session (seen on Android).
        val older = session("older", display3d = false, mode = 0, age = 5000, focused = true)
        val newer = session("newer", tracking = false, age = 10, focused = true)
        for (arr in listOf("[$older,$newer]", "[$newer,$older]")) {
            val f = facts(status(arr))
            assertEquals("newer", f.picked?.packageName)
            assertEquals(Fact.YES, f.threeDOn)
            assertEquals(Fact.NO, f.seesYou)
        }
    }

    @Test
    fun `open-the-runtime button only while it has never been opened`() {
        assertTrue(HomeStatus.showOpenRuntimeButton(StatusProbe.NeverOpened, awaitingUnlock = false))
        assertTrue(HomeStatus.showOpenRuntimeButton(StatusProbe.NotChecked, awaitingUnlock = true))
        val ok = StatusProbe.Ok(RuntimeStatusParser.parse(status("[]")))
        for (p in listOf(ok, StatusProbe.NotChecked, StatusProbe.NotInstalled, StatusProbe.Refused, StatusProbe.Failed("x"))) {
            assertEquals(false, HomeStatus.showOpenRuntimeButton(p, awaitingUnlock = false))
        }
    }

    @Test
    fun `ready only when all is installed, nothing needs attention and just a 3D app is missing`() {
        val idle = facts(status("[]"), services = true)
        val ready = HomeStatus.withReadiness(idle, allInstalled = true, anyAttention = false)
        assertEquals(Verdict.READY, ready.verdict)
        assertEquals(StatusHint.NONE, ready.hint)
        // It claims no 3D.
        assertEquals(Fact.UNKNOWN, ready.threeDOn)
        assertEquals(Fact.UNKNOWN, ready.seesYou)

        assertEquals(idle, HomeStatus.withReadiness(idle, allInstalled = false, anyAttention = false))
        assertEquals(idle, HomeStatus.withReadiness(idle, allInstalled = true, anyAttention = true))
    }

    @Test
    fun `ready never replaces another verdict or another reason for not known`() {
        val others = listOf(
            facts(status("[]")), // no 3D display recognised
            facts(status(null), services = true), // runtime too old to report
            facts(status("[${session("a.b")}]"), services = true),
            facts(status("[${session("a.b", display3d = false, mode = 0)}]"), services = true),
            facts(status("[${session("a.b", display3d = null)}]"), services = true),
            facts(status("[]"), reboot = true, services = true),
            HomeStatus.facts(StatusProbe.NeverOpened, rebootPending = false, displayServicesPresent = true),
            HomeStatus.facts(StatusProbe.NotInstalled, rebootPending = false, displayServicesPresent = true),
        )
        for (f in others) assertEquals(f, HomeStatus.withReadiness(f, allInstalled = true, anyAttention = false))
    }

    @Test
    fun `overlay card leaves Needs attention once granted`() {
        assertEquals(false, HomeStatus.overlayNeedsAttention(true, runtimeInstalled = true))
        assertTrue(HomeStatus.overlayNeedsAttention(false, runtimeInstalled = true))
        assertTrue(HomeStatus.overlayNeedsAttention(null, runtimeInstalled = true))
        // Nothing to switch on before the runtime is there.
        assertEquals(false, HomeStatus.overlayNeedsAttention(null, runtimeInstalled = false))
    }
}
