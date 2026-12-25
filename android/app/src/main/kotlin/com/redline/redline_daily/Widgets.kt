package com.redline.redline_daily

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * What the widgets show, written by the app, plus the ticks made on a widget
 * that the app has not stored yet. The database stays the app's alone.
 */
object WidgetStore {
    const val EXTRA_ACTION = "redline.action"
    private const val SNAPSHOT = "snapshot"
    private const val TICKS = "ticks"

    private fun prefs(c: Context) =
        c.getSharedPreferences("redline_widgets", Context.MODE_PRIVATE)

    fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    fun snapshot(c: Context): JSONObject? =
        prefs(c).getString(SNAPSHOT, null)?.let {
            try { JSONObject(it) } catch (e: Exception) { null }
        }

    fun ticks(c: Context): JSONArray =
        try { JSONArray(prefs(c).getString(TICKS, "[]")) } catch (e: Exception) { JSONArray() }

    @Synchronized
    fun setSnapshot(c: Context, json: String) {
        val s = JSONObject(json)
        // Ticks still waiting for the app must not flicker back to undone.
        val waiting = ticks(c)
        for (i in 0 until waiting.length()) {
            val t = waiting.getJSONObject(i)
            mark(s, t.getString("date"), t.getString("id"), t.getBoolean("done"))
        }
        prefs(c).edit().putString(SNAPSHOT, s.toString()).apply()
        refreshAll(c)
    }

    @Synchronized
    fun dropTicks(c: Context, count: Int) {
        val old = ticks(c)
        val left = JSONArray()
        for (i in count until old.length()) left.put(old.get(i))
        prefs(c).edit().putString(TICKS, left.toString()).apply()
    }

    /** Flips a habit on [day]. */
    @Synchronized
    fun toggle(c: Context, day: String, id: String) {
        // The row was drawn before midnight: show the new day instead.
        if (day != today()) {
            refreshAll(c)
            return
        }
        val s = snapshot(c) ?: return
        val h = habits(s, day).firstOrNull { it.optString("id") == id } ?: return
        val done = !h.optBoolean("done")
        if (!done && !h.optBoolean("undo")) return
        mark(s, day, id, done)
        val t = ticks(c)
        t.put(JSONObject().put("id", id).put("date", day).put("done", done))
        prefs(c).edit()
            .putString(SNAPSHOT, s.toString())
            .putString(TICKS, t.toString())
            .apply()
        refreshAll(c)
    }

    fun habits(s: JSONObject, day: String): List<JSONObject> {
        val list = s.optJSONObject("days")?.optJSONArray(day) ?: return emptyList()
        return (0 until list.length()).mapNotNull { list.optJSONObject(it) }
    }

    private fun mark(s: JSONObject, day: String, id: String, done: Boolean) {
        habits(s, day).firstOrNull { it.optString("id") == id }?.put("done", done)
    }

    fun refreshAll(c: Context) {
        val m = AppWidgetManager.getInstance(c) ?: return
        for (p in listOf(RankWidget(), TargetWidget(), MiniWidget())) {
            val ids = m.getAppWidgetIds(ComponentName(c, p.javaClass))
            if (ids.isNotEmpty()) p.onUpdate(c, m, ids)
        }
    }
}

/** A tick on the mini widget. */
class WidgetTickReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val id = i.getStringExtra("id") ?: return
        val day = i.getStringExtra("day") ?: return
        WidgetStore.toggle(c, day, id)
        MainActivity.channel?.invokeMethod("widgetEvent", null)
    }
}

abstract class HudWidget(private val layout: Int) : AppWidgetProvider() {
    abstract fun fill(c: Context, v: RemoteViews, s: JSONObject?)

    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) {
        for (id in ids) m.updateAppWidget(id, build(c))
    }

    fun build(c: Context): RemoteViews {
        val v = RemoteViews(c.packageName, layout)
        v.setOnClickPendingIntent(R.id.widget_root, openApp(c, null))
        fill(c, v, WidgetStore.snapshot(c))
        return v
    }

    protected fun openApp(c: Context, action: String?): PendingIntent {
        val i = Intent(c, MainActivity::class.java)
            .setAction("redline.open.${action ?: "app"}")
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        if (action != null) i.putExtra(WidgetStore.EXTRA_ACTION, action)
        return PendingIntent.getActivity(
            c, if (action == null) 0 else 1, i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}

/** Rank, level and the way to the next rank. */
class RankWidget : HudWidget(R.layout.widget_rank) {
    override fun fill(c: Context, v: RemoteViews, s: JSONObject?) {
        v.setTextViewText(R.id.rank, s?.optString("rank") ?: "-")
        v.setTextViewText(
            R.id.level,
            if (s == null) c.getString(R.string.widget_open)
            else "LV ${s.optInt("level", 1)} / ${s.optInt("streak")}D STREAK"
        )
        v.setProgressBar(R.id.bar, 100, s?.optInt("toNext") ?: 0, false)
        v.setTextViewText(R.id.remark, s?.optString("remark") ?: "")
    }
}

/** How much of today's target is done. */
class TargetWidget : HudWidget(R.layout.widget_target) {
    override fun fill(c: Context, v: RemoteViews, s: JSONObject?) {
        val list = s?.let { WidgetStore.habits(it, WidgetStore.today()) } ?: emptyList()
        val done = list.count { it.optBoolean("done") }
        v.setTextViewText(R.id.count, "$done/${list.size}")
        v.setProgressBar(R.id.bar, maxOf(list.size, 1), done, false)
        v.setTextViewText(
            R.id.state,
            when {
                s == null -> c.getString(R.string.widget_open)
                list.isEmpty() -> "NOTHING DUE"
                done == list.size -> "TARGET HIT"
                else -> "${list.size - done} TO GO"
            }
        )
    }
}

/** The small app: rank, today's habits to tick, and focus. */
class MiniWidget : HudWidget(R.layout.widget_mini) {
    override fun fill(c: Context, v: RemoteViews, s: JSONObject?) {
        val day = WidgetStore.today()
        val list = s?.let { WidgetStore.habits(it, day) } ?: emptyList()
        val done = list.count { it.optBoolean("done") }
        v.setTextViewText(
            R.id.title,
            if (s == null) "REDLINE DAILY"
            else "RANK ${s.optString("rank")}  /  LV ${s.optInt("level", 1)}"
        )
        v.setTextViewText(R.id.count, "$done/${list.size}")
        v.setProgressBar(R.id.bar, maxOf(list.size, 1), done, false)

        v.removeAllViews(R.id.rows)
        for ((n, h) in list.take(ROWS).withIndex()) {
            val isDone = h.optBoolean("done")
            val row = RemoteViews(c.packageName, R.layout.widget_row)
            row.setImageViewResource(
                R.id.box, if (isDone) R.drawable.widget_box_on else R.drawable.widget_box_off
            )
            row.setTextViewText(R.id.name, h.optString("name"))
            row.setTextColor(R.id.name, if (isDone) 0xFFB4FF94.toInt() else 0xFFFFFFFF.toInt())
            row.setContentDescription(
                R.id.row, h.optString("name") + if (isDone) ", done" else ", not done"
            )
            val id = h.optString("id")
            val tick = Intent(c, WidgetTickReceiver::class.java)
                .setData(Uri.parse("redline://tick/$day/$id"))
                .putExtra("id", id)
                .putExtra("day", day)
            row.setOnClickPendingIntent(
                R.id.row,
                PendingIntent.getBroadcast(
                    c, n, tick, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            )
            v.addView(R.id.rows, row)
        }
        val note = when {
            s == null -> c.getString(R.string.widget_open)
            list.isEmpty() -> "NOTHING DUE TODAY"
            list.size > ROWS -> "+${list.size - ROWS} MORE"
            else -> null
        }
        v.setViewVisibility(R.id.note, if (note == null) View.GONE else View.VISIBLE)
        v.setTextViewText(R.id.note, note ?: "")

        // Focus: a live clock while it runs, otherwise a start button.
        val now = System.currentTimeMillis()
        val ends = s?.optLong("timerEnds") ?: 0L
        val started = s?.optLong("timerStarted") ?: 0L
        val live = ends > now || started > 0
        v.setViewVisibility(R.id.clock, if (live) View.VISIBLE else View.GONE)
        if (live) {
            val at = if (ends > now) ends else started
            v.setChronometer(R.id.clock, SystemClock.elapsedRealtime() + (at - now), null, true)
            v.setChronometerCountDown(R.id.clock, ends > now)
            v.setTextViewText(R.id.focus, s?.optString("timerLabel") ?: "")
        } else {
            v.setTextViewText(R.id.focus, "START FOCUS")
        }
        v.setOnClickPendingIntent(R.id.focus_row, openApp(c, if (live) "timer" else "focus"))
    }

    private companion object {
        const val ROWS = 4
    }
}
