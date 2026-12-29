package com.runtrack.runtrack

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** The streak on the Home screen. The app prepares the text; see lib/home_widget/home_widget.dart. */
class StreakWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        manager.updateAppWidget(ids, views(context))
    }

    companion object {
        private const val STORE = "widget"
        private const val DAYS = "days"

        fun update(context: Context, days: String) {
            context.getSharedPreferences(STORE, Context.MODE_PRIVATE).edit().putString(DAYS, days).apply()
            AppWidgetManager.getInstance(context)
                ?.updateAppWidget(ComponentName(context, StreakWidget::class.java), views(context))
        }

        private fun views(context: Context): RemoteViews {
            val day = today(context)
            val open = PendingIntent.getActivity(
                context, 2,
                Intent(context, MainActivity::class.java)
                    .setAction(Intent.ACTION_MAIN)
                    .addCategory(Intent.CATEGORY_LAUNCHER)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            return RemoteViews(context.packageName, R.layout.streak_widget).apply {
                setTextViewText(R.id.streak, day?.getString("streak") ?: "RunTrack")
                setTextViewText(R.id.today, day?.getString("today") ?: "Open the app once to start")
                setTextViewText(R.id.week, day?.getString("week") ?: "")
                setOnClickPendingIntent(R.id.widget, open)
            }
        }

        /** The latest prepared day that is not after today. */
        private fun today(context: Context): JSONObject? {
            val saved = context.getSharedPreferences(STORE, Context.MODE_PRIVATE).getString(DAYS, null) ?: return null
            return try {
                val days = JSONArray(saved)
                val now = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
                (0 until days.length()).map(days::getJSONObject)
                    .let { all -> all.lastOrNull { it.getString("date") <= now } ?: all.firstOrNull() }
            } catch (e: org.json.JSONException) {
                null
            }
        }
    }
}
