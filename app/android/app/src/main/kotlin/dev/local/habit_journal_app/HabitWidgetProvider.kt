package dev.local.habit_journal_app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

/**
 * Compact Android home-screen checklist widget backed by `home_widget`.
 * Reads `today_habits_json` written by `HomeWidgetService.syncTodaySummary()`
 * and wires each visible row to toggle its own habit via `habitjournal://toggle?id=<id>`.
 */
class HabitWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val rowIds = intArrayOf(
            R.id.widget_row_0,
            R.id.widget_row_1,
            R.id.widget_row_2,
            R.id.widget_row_3,
            R.id.widget_row_4,
        )

        val entries = mutableListOf<Triple<String, String, String>>()
        val raw = widgetData.getString("today_habits_json", null)
        if (!raw.isNullOrEmpty()) {
            runCatching {
                val root = JSONObject(raw)
                val habits = root.optJSONArray("habits")
                if (habits != null) {
                    for (i in 0 until minOf(habits.length(), rowIds.size)) {
                        val h = habits.getJSONObject(i)
                        val id = h.optString("id")
                        val name = h.optString("name")
                        val status = h.optString("status")
                        if (id.isNotEmpty() && name.isNotEmpty()) {
                            entries.add(Triple(id, name, status))
                        }
                    }
                }
            }
        }

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.habit_widget)
            views.setTextViewText(R.id.widget_title, "Today’s Habits")

            val openIntent = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("habitjournal://open?route=/today"),
            )
            views.setOnClickPendingIntent(R.id.widget_root, openIntent)
            views.setOnClickPendingIntent(R.id.widget_title, openIntent)
            views.setOnClickPendingIntent(R.id.widget_empty, openIntent)

            if (entries.isEmpty()) {
                views.setViewVisibility(R.id.widget_empty, View.VISIBLE)
                for (rowId in rowIds) {
                    views.setViewVisibility(rowId, View.GONE)
                }
            } else {
                views.setViewVisibility(R.id.widget_empty, View.GONE)
                for (i in rowIds.indices) {
                    val rowId = rowIds[i]
                    if (i < entries.size) {
                        val (id, name, status) = entries[i]
                        val mark = when (status) {
                            "done" -> "✓"
                            "skip" -> "—"
                            else -> "○"
                        }
                        views.setTextViewText(rowId, "$mark  $name")
                        views.setViewVisibility(rowId, View.VISIBLE)
                        val toggleIntent = HomeWidgetLaunchIntent.getActivity(
                            context,
                            MainActivity::class.java,
                            Uri.parse("habitjournal://toggle?id=${Uri.encode(id)}"),
                        )
                        views.setOnClickPendingIntent(rowId, toggleIntent)
                    } else {
                        views.setViewVisibility(rowId, View.GONE)
                    }
                }
            }

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
