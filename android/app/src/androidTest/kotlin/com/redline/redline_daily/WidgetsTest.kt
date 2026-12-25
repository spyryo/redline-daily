package com.redline.redline_daily

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.widget.FrameLayout
import android.widget.TextView
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/** Draws the widgets the way a launcher does, and ticks a habit on one. */
@RunWith(AndroidJUnit4::class)
class WidgetsTest {
    private val c: Context = InstrumentationRegistry.getInstrumentation().targetContext

    private fun habit(id: String, name: String, done: Boolean, undo: Boolean = true) =
        JSONObject().put("id", id).put("name", name).put("done", done).put("undo", undo)

    @Before
    fun seed() {
        WidgetStore.dropTicks(c, 1000)
        WidgetStore.setSnapshot(c, JSONObject()
            .put("rank", "A").put("level", 6).put("streak", 12).put("toNext", 60)
            .put("remark", "LOCKED IN.")
            .put("days", JSONObject().put(WidgetStore.today(), JSONArray()
                .put(habit("a", "Read 20 pages", false))
                .put(habit("b", "Gym", true))
                .put(habit("c", "Water", true, undo = false))))
            .toString())
    }

    private fun draw(w: HudWidget, name: String, wDp: Int, hDp: Int): View {
        lateinit var v: View
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            val d = c.resources.displayMetrics.density
            val parent = FrameLayout(c)
            v = w.build(c).apply(c, parent)
            val x = View.MeasureSpec.makeMeasureSpec((wDp * d).toInt(), View.MeasureSpec.EXACTLY)
            val y = View.MeasureSpec.makeMeasureSpec((hDp * d).toInt(), View.MeasureSpec.EXACTLY)
            v.measure(x, y)
            v.layout(0, 0, v.measuredWidth, v.measuredHeight)
            val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888)
            v.draw(Canvas(b))
            val dir = InstrumentationRegistry.getArguments().getString("additionalTestOutputDir")
                ?: c.getExternalFilesDir(null)!!.path
            File(dir).mkdirs()
            File(dir, "$name.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
        }
        return v
    }

    private fun text(v: View, id: Int) = v.findViewById<TextView>(id).text.toString()

    /** The launcher icon as this phone draws it: the azure graph. */
    @Test
    fun launcherIconIsTheGraph() {
        val icon = c.packageManager.getApplicationIcon(c.packageName)
        val b = Bitmap.createBitmap(432, 432, Bitmap.Config.ARGB_8888)
        icon.setBounds(0, 0, 432, 432)
        icon.draw(Canvas(b))
        File(c.getExternalFilesDir(null)!!, "launcher_icon.png").outputStream()
            .use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
        val colours = (0 until 432 * 432 step 7).map { b.getPixel(it % 432, it / 432) }.toSet()
        assertTrue(0xFF1467BE.toInt() in colours)
        assertTrue(0xFFB4FF94.toInt() in colours)
    }

    @Test
    fun widgetsShowTheSnapshot() {
        assertEquals("A", text(draw(RankWidget(), "widget_rank", 170, 170), R.id.rank))
        val target = draw(TargetWidget(), "widget_target", 170, 170)
        assertEquals("2/3", text(target, R.id.count))
        assertEquals("1 TO GO", text(target, R.id.state))
        val mini = draw(MiniWidget(), "widget_mini", 340, 340)
        assertEquals("2/3", text(mini, R.id.count))
        assertEquals("START FOCUS", text(mini, R.id.focus))
    }

    @Test
    fun aTickIsShownAtOnceAndKeptForTheApp() {
        val day = WidgetStore.today()
        WidgetStore.toggle(c, day, "a")
        assertEquals("TARGET HIT", text(draw(TargetWidget(), "widget_target_hit", 170, 170), R.id.state))
        assertEquals(1, WidgetStore.ticks(c).length())
        // A counted habit cannot be unticked; yesterday's row does nothing.
        WidgetStore.toggle(c, day, "c")
        WidgetStore.toggle(c, "2020-01-01", "b")
        assertEquals(1, WidgetStore.ticks(c).length())
        WidgetStore.dropTicks(c, 1)
        assertEquals(0, WidgetStore.ticks(c).length())
    }
}
