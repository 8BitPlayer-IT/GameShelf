package io.github.eightbitplayer.gameshelf

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import io.github.eightbitplayer.gameshelf.CoverLibrary.Cover

/**
 * Widget della schermata home: la copertina di un gioco della libreria scelto a caso.
 *
 * Da Impostazioni → Widget si sceglie fra quali giochi pescare (tutta la libreria, un gioco
 * solo o una scelta) e ogni quante ore cambiare, da 1 a 24. Android sveglia il widget una
 * volta all'ora (updatePeriodMillis in cover_widget_info.xml): a ogni sveglia la copertina
 * cambia solo se è passata la cadenza scelta. Così non servono allarmi né permessi in più.
 *
 * Legge direttamente il database dell'app in sola lettura, quindi è sempre allineato alla
 * libreria senza bisogno di sincronizzazioni; la configurazione invece arriva dall'app
 * (configure) e sta nelle preferenze, che si leggono anche dove il database non si apre.
 * Toccandolo si apre la scheda del gioco.
 */
class CoverWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        update(context, manager, appWidgetIds, Rotation.IF_DUE)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        // Ridimensionamento: stessa copertina, solo ridisegnata.
        update(context, manager, intArrayOf(appWidgetId), Rotation.KEEP)
    }

    /** Quando cambiare copertina. */
    private enum class Rotation {
        /** Tenere quella attuale, se è ancora fra quelle ammesse. */
        KEEP,

        /** Cambiarla se è passata la cadenza scelta: la sveglia oraria di Android. */
        IF_DUE,

        /** Cambiarla subito: il pulsante nelle impostazioni. */
        NOW,
    }

    companion object {
        const val EXTRA_GAME_ID = "io.github.eightbitplayer.gameshelf.GAME_ID"
        private const val PREFS = "cover_widget"
        private const val KEY_LAST_ID = "last_game_id"
        private const val KEY_LAST_AT = "last_change_at"
        private const val KEY_HOURS = "interval_hours"
        private const val KEY_GAME_IDS = "game_ids"
        private const val MAX_SIDE = 720
        private const val HOUR = 60 * 60 * 1000L

        /**
         * La sveglia oraria di Android arriva con qualche minuto di tolleranza in un senso o
         * nell'altro: senza margine, con la cadenza di un'ora, una sveglia arrivata con un
         * minuto di anticipo farebbe saltare il cambio fino all'ora dopo.
         */
        private const val TOLERANCE = 10 * 60 * 1000L

        /**
         * Salva la configurazione scelta nell'app e ridisegna i widget. [gameIds] vuoto
         * significa tutta la libreria. La copertina attuale resta se è ancora ammessa.
         */
        fun configure(context: Context, intervalHours: Int, gameIds: List<Long>) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putInt(KEY_HOURS, intervalHours.coerceIn(1, 24))
                .putString(KEY_GAME_IDS, gameIds.joinToString(","))
                .apply()
            refreshAll(context)
        }

        /** Ridisegna i widget tenendo la copertina attuale, se il gioco esiste ancora. */
        fun refreshAll(context: Context) = updateAll(context, Rotation.KEEP)

        /** Cambia subito la copertina di tutti i widget. */
        fun rotateAll(context: Context) = updateAll(context, Rotation.NOW)

        private fun updateAll(context: Context, rotation: Rotation) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, CoverWidgetProvider::class.java))
            if (ids.isNotEmpty()) update(context, manager, ids, rotation)
        }

        private fun update(context: Context, manager: AppWidgetManager, ids: IntArray, rotation: Rotation) {
            val cover = pickCover(context, rotation)
            val bitmap = cover?.let { CoverLibrary.decodeScaled(it.file, MAX_SIDE) }
            for (id in ids) manager.updateAppWidget(id, buildViews(context, cover, bitmap))
        }

        private fun pickCover(context: Context, rotation: Rotation): Cover? {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val lastId = prefs.getLong(KEY_LAST_ID, Long.MIN_VALUE)
            val covers = CoverLibrary.read(context)
            if (covers.isEmpty()) return null

            // I giochi scelti nelle impostazioni. Se nessuno ha (più) una copertina, o se il
            // database non si è potuto leggere e le copertine non hanno un id, si pesca da
            // tutte: meglio una copertina qualsiasi che un widget vuoto.
            val pool = CoverLibrary.filter(covers, CoverLibrary.parseIds(prefs.getString(KEY_GAME_IDS, "")))

            val current = pool.firstOrNull { it.gameId == lastId }
            val now = System.currentTimeMillis()
            val elapsed = now - prefs.getLong(KEY_LAST_AT, 0L)
            val hours = prefs.getInt(KEY_HOURS, 1).coerceIn(1, 24)
            // Un orologio spostato all'indietro darebbe un tempo trascorso negativo, e la
            // copertina non cambierebbe più fino a recuperarlo: lo si conta come scaduto.
            val due = elapsed < 0 || elapsed >= hours * HOUR - TOLERANCE
            val keep = current != null && when (rotation) {
                Rotation.KEEP -> true
                Rotation.IF_DUE -> !due
                Rotation.NOW -> pool.size == 1
            }
            if (keep) return current

            // A caso, ma mai la stessa di prima se ce n'è più d'una.
            val chosen = pool.filter { it.gameId != lastId }.ifEmpty { pool }.random()
            prefs.edit().putLong(KEY_LAST_ID, chosen.gameId).putLong(KEY_LAST_AT, now).apply()
            return chosen
        }

        private fun buildViews(context: Context, cover: Cover?, bitmap: Bitmap?): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.cover_widget)
            if (cover == null || bitmap == null) {
                views.setViewVisibility(R.id.widget_cover, View.GONE)
                views.setViewVisibility(R.id.widget_title, View.GONE)
                views.setViewVisibility(R.id.widget_empty, View.VISIBLE)
            } else {
                views.setViewVisibility(R.id.widget_empty, View.GONE)
                views.setViewVisibility(R.id.widget_cover, View.VISIBLE)
                views.setImageViewBitmap(R.id.widget_cover, bitmap)
                views.setContentDescription(R.id.widget_cover, cover.title)
                views.setTextViewText(R.id.widget_title, cover.title)
                views.setViewVisibility(R.id.widget_title, if (cover.title.isEmpty()) View.GONE else View.VISIBLE)
            }
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
                if (cover != null && cover.gameId > 0) putExtra(EXTRA_GAME_ID, cover.gameId)
            }
            val pending = PendingIntent.getActivity(
                context,
                0,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)
            return views
        }
    }
}
