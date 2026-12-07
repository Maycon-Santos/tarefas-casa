package br.casa.tarefas.tarefas_casa

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.util.Calendar
import java.util.Locale

/**
 * Widget "Tarefas de hoje": mostra o progresso, a próxima tarefa (com botão
 * ✓ para marcar sem abrir o app) e as demais pendentes.
 * Os dados vêm do app (lib/platform/home_widget_bridge.dart).
 */
class TarefasWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val savedDay = widgetData.getString("day", null)
        val stale = savedDay != logicalToday()

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.tarefas_widget).apply {
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
                )

                if (stale) {
                    // Virou o dia e o app ainda não atualizou o widget.
                    setTextViewText(R.id.widget_headline, "Novo dia! Toque para ver as tarefas 🚀")
                    setTextViewText(R.id.widget_progress_text, "")
                    setProgressBar(R.id.widget_progress, 1, 0, false)
                    setViewVisibility(R.id.widget_next_row, View.GONE)
                    setTextViewText(R.id.widget_others, "")
                } else {
                    val done = widgetData.getString("done", "0")?.toIntOrNull() ?: 0
                    val total = widgetData.getString("total", "0")?.toIntOrNull() ?: 0
                    setTextViewText(R.id.widget_headline, widgetData.getString("headline", "") ?: "")
                    setTextViewText(R.id.widget_progress_text, widgetData.getString("progress", "") ?: "")
                    setProgressBar(R.id.widget_progress, if (total == 0) 1 else total, done, false)

                    val nextId = widgetData.getString("next_id", "") ?: ""
                    if (nextId.isEmpty()) {
                        setViewVisibility(R.id.widget_next_row, View.GONE)
                    } else {
                        setViewVisibility(R.id.widget_next_row, View.VISIBLE)
                        setTextViewText(R.id.widget_next_name, widgetData.getString("next_name", "") ?: "")
                        val doneIntent = HomeWidgetBackgroundIntent.getBroadcast(
                            context,
                            Uri.parse("tarefas://done?id=${Uri.encode(nextId)}&day=$savedDay"),
                        )
                        setOnClickPendingIntent(R.id.widget_done_button, doneIntent)
                    }
                    setTextViewText(R.id.widget_others, widgetData.getString("others", "") ?: "")
                }
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    /** Mesmo critério do app: o dia começa às 04:00. */
    private fun logicalToday(): String {
        val c = Calendar.getInstance()
        c.add(Calendar.HOUR_OF_DAY, -4)
        return String.format(
            Locale.US, "%04d-%02d-%02d",
            c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH),
        )
    }
}
