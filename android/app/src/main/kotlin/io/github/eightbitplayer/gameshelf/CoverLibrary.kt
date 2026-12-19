package io.github.eightbitplayer.gameshelf

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.File

/**
 * Le copertine della libreria come le leggono il widget e il salvaschermo, che girano fuori
 * dall'app: aprono il database in sola lettura, senza passare da Flutter.
 */
object CoverLibrary {

    /** [year] è l'anno di uscita, se c'è: lo mostra il salvaschermo sotto il titolo. */
    class Cover(val gameId: Long, val title: String, val file: File, val year: Int? = null)

    /** Cartella dei documenti di Flutter: lì stanno il database e le copertine. */
    fun documents(context: Context): File = context.getDir("flutter", Context.MODE_PRIVATE)

    /**
     * Tutti i giochi con una copertina che esiste davvero su disco.
     *
     * Se il database non si apre - occupato, o SQLite di sistema troppo vecchio per lo schema
     * (Android 11 non conosce le colonne generate) - si ripiega sulle sole immagini, senza
     * titolo e con un id negativo che non apre alcuna scheda.
     */
    fun read(context: Context): List<Cover> {
        val documents = documents(context)
        try {
            open(documents)?.use { db ->
                db.rawQuery("SELECT id, title, cover_path, release_year FROM games WHERE cover_path IS NOT NULL", null)
                    .use { cursor ->
                        val covers = ArrayList<Cover>()
                        while (cursor.moveToNext()) {
                            val file = File(documents, cursor.getString(2))
                            val year = if (cursor.isNull(3)) null else cursor.getInt(3)
                            if (file.exists()) covers.add(Cover(cursor.getLong(0), cursor.getString(1), file, year))
                        }
                        return covers
                    }
            }
        } catch (e: Exception) {
            // Si ripiega sui file, qui sotto.
        }
        val files = File(documents, "covers").listFiles { file -> file.extension.equals("jpg", true) }
        return files?.map { Cover(fileId(it), "", it) } ?: emptyList()
    }

    /** Solo i giochi [wanted]; se nessuno c'è (più), tutti: meglio una copertina qualsiasi che niente. */
    fun filter(covers: List<Cover>, wanted: Set<Long>): List<Cover> =
        if (wanted.isEmpty()) covers else covers.filter { it.gameId in wanted }.ifEmpty { covers }

    /** Legge «1,5,9» come salvato nelle preferenze. */
    fun parseIds(text: String?): Set<Long> =
        text.orEmpty().split(',').mapNotNull { it.trim().toLongOrNull() }.toSet()

    /** L'immagine ridotta finché il lato lungo non scende sotto [maxSide], a metà per volta. */
    fun decodeScaled(file: File, maxSide: Int, config: Bitmap.Config = Bitmap.Config.RGB_565): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, bounds)
        if (bounds.outWidth <= 0) return null
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxSide) sample *= 2
        return BitmapFactory.decodeFile(
            file.path,
            BitmapFactory.Options().apply {
                inSampleSize = sample
                inPreferredConfig = config
            },
        )
    }

    private fun open(documents: File): SQLiteDatabase? {
        val database = File(documents, "gameshelf.sqlite")
        if (!database.exists()) return null
        return SQLiteDatabase.openDatabase(database.path, null, SQLiteDatabase.OPEN_READONLY)
    }

    /** Id negativo e stabile per le copertine lette senza database: non aprono alcuna scheda. */
    private fun fileId(file: File): Long = -(file.name.hashCode().toLong() and 0x7FFFFFFF) - 1
}
