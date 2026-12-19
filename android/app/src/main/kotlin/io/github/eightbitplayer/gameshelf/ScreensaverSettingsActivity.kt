package io.github.eightbitplayer.gameshelf

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * L'ingranaggio accanto a GameShelf nelle impostazioni del salvaschermo di Android: apre
 * l'app su Impostazioni → Salvaschermo e si chiude subito, senza mostrare niente.
 *
 * Serve un'attività a parte perché Android la apre per nome, senza poterle passare dati.
 */
class ScreensaverSettingsActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        startActivity(
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(MainActivity.EXTRA_SCREEN, MainActivity.SCREEN_SCREENSAVER)
            },
        )
        finish()
    }
}
