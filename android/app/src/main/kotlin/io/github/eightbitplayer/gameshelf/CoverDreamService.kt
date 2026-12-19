package io.github.eightbitplayer.gameshelf

import android.animation.ValueAnimator
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.service.dreams.DreamService
import android.view.View
import android.view.animation.DecelerateInterpolator
import android.widget.ImageView
import android.widget.TextView
import io.github.eightbitplayer.gameshelf.CoverLibrary.Cover
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.random.Random

/**
 * Salvaschermo di Android («Screen saver» nelle impostazioni dello schermo): le copertine
 * della libreria una dopo l'altra, mentre il telefono è in carica.
 *
 * Sullo sfondo la copertina stessa, sfocata e scurita; sopra la copertina l'orologio, sotto
 * titolo e anno, ciascuno in un riquadro trasparente che resta leggibile su ogni sfondo.
 * Al cambio la copertina si dissolve nella successiva e intanto si allarga o si stringe fino
 * alle proporzioni nuove, con i riquadri che la seguono.
 *
 * Come il widget legge il database da solo, in sola lettura; la configurazione arriva
 * dall'app (configure) e sta nelle preferenze. Le copertine scorrono in ordine casuale senza
 * ripetersi finché non sono passate tutte; a ogni giro la libreria si rilegge, così entrano
 * anche quelle aggiunte nel frattempo.
 *
 * Non è interattivo: il primo tocco chiude il salvaschermo, come vuole Android.
 */
class CoverDreamService : DreamService() {

    private val main = Handler(Looper.getMainLooper())
    private var worker: ExecutorService? = null

    private var settings = Settings()
    private var queue = ArrayDeque<Cover>()
    private var lastId = Long.MIN_VALUE

    private var views: Views? = null
    private var current: Slide? = null
    private var front = 0
    private var resize: ValueAnimator? = null

    private val advance = Runnable { showNext() }

    /** Una copertina pronta da mostrare: immagine, sfondo già sfocato e testi. */
    private class Slide(val title: String, val year: String, val cover: Bitmap, val background: Bitmap?)

    private class Views(service: DreamService) {
        val group: View = service.findViewById(R.id.dream_group)
        val backgrounds: Array<ImageView> = arrayOf(
            service.findViewById(R.id.dream_background_a),
            service.findViewById(R.id.dream_background_b),
        )
        val scrim: View = service.findViewById(R.id.dream_scrim)
        val frame: View = service.findViewById(R.id.dream_cover_frame)
        val covers: Array<ImageView> = arrayOf(
            service.findViewById(R.id.dream_cover_a),
            service.findViewById(R.id.dream_cover_b),
        )
        val clock: View = service.findViewById(R.id.dream_clock)
        val info: View = service.findViewById(R.id.dream_info)
        val title: TextView = service.findViewById(R.id.dream_title)
        val year: TextView = service.findViewById(R.id.dream_year)
        val empty: View = service.findViewById(R.id.dream_empty)
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        settings = Settings.read(this)
        isInteractive = false
        isFullscreen = true
        isScreenBright = !settings.dim
        inflate()
    }

    /** Il telefono girato sul supporto: si passa all'altro layout con la stessa copertina. */
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (views != null) inflate()
    }

    override fun onDreamingStarted() {
        super.onDreamingStarted()
        worker = Executors.newSingleThreadExecutor()
        showNext()
    }

    override fun onDreamingStopped() {
        stop()
        super.onDreamingStopped()
    }

    override fun onDetachedFromWindow() {
        stop()
        super.onDetachedFromWindow()
    }

    private fun stop() {
        main.removeCallbacks(advance)
        resize?.cancel()
        worker?.shutdownNow()
        worker = null
    }

    private fun inflate() {
        resize?.cancel()
        resize = null
        setContentView(R.layout.cover_dream)
        val v = Views(this)
        views = v
        front = 0
        // Gli angoli arrotondati della forma di sfondo ritagliano anche le immagini.
        v.frame.clipToOutline = true
        v.clock.visibility = if (settings.showClock) View.VISIBLE else View.GONE
        v.title.maxWidth = titleWidth()
        if (settings.dim) {
            // Più scuro: anche sfondo, copertina e testi, non solo la retroilluminazione.
            v.scrim.setBackgroundColor(DIM_SCRIM)
            v.group.alpha = DIM_ALPHA
            v.empty.alpha = DIM_ALPHA
        }
        current?.let { show(it, animate = false) }
    }

    /** Lo spazio massimo per la copertina: in verticale sta al centro, in orizzontale a sinistra. */
    private fun coverBox(): Pair<Int, Int> {
        val metrics = resources.displayMetrics
        return if (landscape()) {
            Pair((metrics.widthPixels * 0.42f).toInt(), (metrics.heightPixels * 0.80f).toInt())
        } else {
            Pair((metrics.widthPixels * 0.78f).toInt(), (metrics.heightPixels * 0.48f).toInt())
        }
    }

    private fun titleWidth(): Int {
        val width = resources.displayMetrics.widthPixels
        return if (landscape()) (width * 0.5f).toInt() - dp(92) else (width * 0.84f).toInt() - dp(40)
    }

    private fun landscape(): Boolean = resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).roundToInt()

    /** Prepara in background la prossima copertina, poi la mostra e programma la successiva. */
    private fun showNext() {
        val executor = worker ?: return
        val box = coverBox()
        val maxSide = maxOf(box.first, box.second)
        executor.execute {
            val slide = nextSlide(maxSide)
            main.post {
                if (worker == null) return@post
                if (slide == null) showEmpty() else show(slide, animate = true)
                main.postDelayed(advance, settings.seconds * 1000L)
            }
        }
    }

    /** La prossima copertina che si riesce a leggere; un file rovinato si salta. */
    private fun nextSlide(maxSide: Int): Slide? {
        repeat(ATTEMPTS) {
            val cover = nextCover() ?: return null
            load(cover, maxSide)?.let { return it }
        }
        return null
    }

    /** La prossima del giro; a giro finito si rilegge la libreria e si rimescola. */
    private fun nextCover(): Cover? {
        if (queue.isEmpty()) {
            val pool = CoverLibrary.filter(CoverLibrary.read(this), settings.gameIds).shuffled()
            // Il nuovo giro non comincia con la copertina appena mostrata.
            queue = ArrayDeque(
                if (pool.size > 1 && pool.first().gameId == lastId) pool.drop(1) + pool.first() else pool,
            )
        }
        return queue.removeFirstOrNull()?.also { lastId = it.gameId }
    }

    private fun load(cover: Cover, maxSide: Int): Slide? {
        val bitmap = CoverLibrary.decodeScaled(cover.file, maxSide, Bitmap.Config.ARGB_8888) ?: return null
        // Per lo sfondo basta una versione minuscola: il decoder la legge già ridotta.
        val background = CoverLibrary.decodeScaled(cover.file, BLUR_SIDE * 2)?.let(::blur)
        return Slide(cover.title, cover.year?.toString().orEmpty(), bitmap, background)
    }

    private fun show(slide: Slide, animate: Boolean) {
        val v = views ?: return
        current = slide
        v.empty.visibility = View.GONE
        v.group.visibility = View.VISIBLE

        val next = 1 - front
        crossfade(v.covers[next], v.covers[front], slide.cover, animate)
        crossfade(v.backgrounds[next], v.backgrounds[front], slide.background, animate)
        front = next
        v.covers[front].contentDescription = slide.title

        val (maxWidth, maxHeight) = coverBox()
        val scale = min(maxWidth.toFloat() / slide.cover.width, maxHeight.toFloat() / slide.cover.height)
        resizeCover((slide.cover.width * scale).roundToInt(), (slide.cover.height * scale).roundToInt(), animate)

        // Titolo e anno: dissolvenza in uscita, testo nuovo, dissolvenza in entrata.
        v.info.animate().cancel()
        if (animate && v.info.visibility == View.VISIBLE) {
            v.info.animate().alpha(0f).setDuration(FADE / 3).withEndAction {
                setInfo(v, slide)
                v.info.animate().alpha(1f).setDuration(FADE / 2).start()
            }.start()
        } else {
            setInfo(v, slide)
            v.info.alpha = 1f
        }
        shift(animate)
    }

    private fun setInfo(v: Views, slide: Slide) {
        v.title.text = slide.title
        v.title.visibility = if (slide.title.isEmpty()) View.GONE else View.VISIBLE
        v.year.text = slide.year
        v.year.visibility = if (slide.year.isEmpty()) View.GONE else View.VISIBLE
        val hasText = slide.title.isNotEmpty() || slide.year.isNotEmpty()
        v.info.visibility = if (settings.showInfo && hasText) View.VISIBLE else View.GONE
    }

    private fun crossfade(incoming: ImageView, outgoing: ImageView, bitmap: Bitmap?, animate: Boolean) {
        incoming.animate().cancel()
        outgoing.animate().cancel()
        incoming.setImageBitmap(bitmap)
        if (animate) {
            incoming.animate().alpha(1f).setDuration(FADE).start()
            outgoing.animate().alpha(0f).setDuration(FADE).withEndAction { outgoing.setImageDrawable(null) }.start()
        } else {
            incoming.alpha = 1f
            outgoing.alpha = 0f
            outgoing.setImageDrawable(null)
        }
    }

    /**
     * Porta la copertina alla dimensione nuova. Animandola, le due immagini (ritagliate al
     * centro) passano dalle proporzioni vecchie alle nuove mentre si dissolvono una nell'altra,
     * e orologio e titolo, agganciati alla copertina, scivolano con lei.
     */
    private fun resizeCover(width: Int, height: Int, animate: Boolean) {
        val frame = views?.frame ?: return
        val params = frame.layoutParams
        resize?.cancel()
        val fromWidth = params.width
        val fromHeight = params.height
        if (!animate || fromWidth <= 0 || fromHeight <= 0) {
            params.width = width
            params.height = height
            frame.layoutParams = params
            return
        }
        resize = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = FADE
            interpolator = DecelerateInterpolator()
            addUpdateListener { animator ->
                val t = animator.animatedValue as Float
                params.width = (fromWidth + (width - fromWidth) * t).roundToInt()
                params.height = (fromHeight + (height - fromHeight) * t).roundToInt()
                frame.layoutParams = params
            }
            start()
        }
    }

    private fun showEmpty() {
        val v = views ?: return
        current = null
        v.group.visibility = View.GONE
        for (image in v.backgrounds + v.covers) image.setImageDrawable(null)
        v.empty.visibility = View.VISIBLE
        shift(animate = true)
    }

    /**
     * Sposta un poco tutto a ogni cambio: sugli schermi OLED un'immagine ferma per ore
     * (l'orologio, i bordi dei riquadri) può lasciare il segno.
     */
    private fun shift(animate: Boolean) {
        val v = views ?: return
        val range = dp(SHIFT_DP).toFloat()
        val x = Random.nextFloat() * 2 * range - range
        val y = Random.nextFloat() * 2 * range - range
        for (view in arrayOf(v.group, v.empty)) {
            if (animate) {
                view.animate().translationX(x).translationY(y).setDuration(FADE).start()
            } else {
                view.translationX = x
                view.translationY = y
            }
        }
    }

    /**
     * Sfocatura dello sfondo: l'immagine ridotta a pochi pixel e passata più volte con una
     * media sui vicini, che somiglia a una sfocatura gaussiana. Ingrandita a tutto schermo
     * resta morbida. Funziona allo stesso modo su ogni versione di Android.
     */
    private fun blur(source: Bitmap): Bitmap {
        val scale = BLUR_SIDE.toFloat() / maxOf(source.width, source.height)
        val width = maxOf(1, (source.width * scale).roundToInt())
        val height = maxOf(1, (source.height * scale).roundToInt())
        val small = Bitmap.createScaledBitmap(source, width, height, true)
        val pixels = IntArray(width * height)
        small.getPixels(pixels, 0, width, 0, 0, width, height)
        val temp = IntArray(pixels.size)
        repeat(BLUR_PASSES) {
            boxBlur(pixels, temp, width, height, horizontal = true)
            boxBlur(temp, pixels, width, height, horizontal = false)
        }
        return Bitmap.createBitmap(pixels, width, height, Bitmap.Config.ARGB_8888)
    }

    /** Media dei [BLUR_RADIUS] vicini per lato, lungo le righe o lungo le colonne. */
    private fun boxBlur(source: IntArray, target: IntArray, width: Int, height: Int, horizontal: Boolean) {
        val lines = if (horizontal) height else width
        val length = if (horizontal) width else height
        val count = 2 * BLUR_RADIUS + 1
        for (line in 0 until lines) {
            for (i in 0 until length) {
                var red = 0
                var green = 0
                var blue = 0
                for (k in -BLUR_RADIUS..BLUR_RADIUS) {
                    // Ai bordi si ripete l'ultimo pixel, così lo sfondo non si scurisce ai lati.
                    val j = (i + k).coerceIn(0, length - 1)
                    val pixel = source[if (horizontal) line * width + j else j * width + line]
                    red += pixel shr 16 and 0xFF
                    green += pixel shr 8 and 0xFF
                    blue += pixel and 0xFF
                }
                target[if (horizontal) line * width + i else i * width + line] =
                    (0xFF shl 24) or ((red / count) shl 16) or ((green / count) shl 8) or (blue / count)
            }
        }
    }

    /** La configurazione scelta in Impostazioni → Salvaschermo. */
    class Settings(
        val seconds: Int = 20,
        val gameIds: Set<Long> = emptySet(),
        val showInfo: Boolean = true,
        val showClock: Boolean = true,
        val dim: Boolean = false,
    ) {
        companion object {
            private const val PREFS = "screensaver"

            fun read(context: Context): Settings {
                val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                return Settings(
                    seconds = prefs.getInt("seconds", 20).coerceIn(5, 600),
                    gameIds = CoverLibrary.parseIds(prefs.getString("game_ids", "")),
                    showInfo = prefs.getBoolean("show_info", true),
                    showClock = prefs.getBoolean("show_clock", true),
                    dim = prefs.getBoolean("dim", false),
                )
            }

            /** Salva la configurazione mandata dall'app; vale dal prossimo avvio del salvaschermo. */
            fun save(
                context: Context,
                seconds: Int,
                gameIds: List<Long>,
                showInfo: Boolean,
                showClock: Boolean,
                dim: Boolean,
            ) {
                context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                    .putInt("seconds", seconds)
                    .putString("game_ids", gameIds.joinToString(","))
                    .putBoolean("show_info", showInfo)
                    .putBoolean("show_clock", showClock)
                    .putBoolean("dim", dim)
                    .apply()
            }
        }
    }

    private companion object {
        const val FADE = 1200L
        const val SHIFT_DP = 12
        const val ATTEMPTS = 5

        /** Lato lungo dell'immagine da sfocare, in pixel: piccola, perché va solo sfumata. */
        const val BLUR_SIDE = 48
        const val BLUR_RADIUS = 3
        const val BLUR_PASSES = 3

        /** Velo sopra lo sfondo con «Schermo più scuro» (normalmente è al 42%). */
        const val DIM_SCRIM = 0xB3000000.toInt()
        const val DIM_ALPHA = 0.6f
    }
}
