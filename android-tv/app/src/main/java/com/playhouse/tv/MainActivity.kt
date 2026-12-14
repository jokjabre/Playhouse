package com.playhouse.tv

import android.annotation.SuppressLint
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.os.SystemClock
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.OnBackPressedCallback
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat

class MainActivity : AppCompatActivity() {

    private lateinit var webView: WebView
    private var lastBackPressMs: Long = 0L

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        enableImmersiveFullscreen()

        webView = WebView(this).apply {
            setBackgroundColor(Color.parseColor("#0F172A"))
            isFocusable = true
            isFocusableInTouchMode = true
            setLayerType(View.LAYER_TYPE_HARDWARE, null)

            settings.apply {
                javaScriptEnabled = true
                domStorageEnabled = true
                databaseEnabled = true
                mediaPlaybackRequiresUserGesture = false
                cacheMode = WebSettings.LOAD_DEFAULT
                useWideViewPort = true
                loadWithOverviewMode = true
                userAgentString = "$userAgentString PlayhouseAndroidTV/1.0"
            }

            webChromeClient = WebChromeClient()
            webViewClient = createPlayhouseWebViewClient()
        }

        if (BuildConfig.DEBUG) {
            WebView.setWebContentsDebuggingEnabled(true)
        }

        setContentView(webView)
        webView.requestFocus()

        onBackPressedDispatcher.addCallback(
            this,
            object : OnBackPressedCallback(true) {
                override fun handleOnBackPressed() {
                    handleTvBackPress()
                }
            }
        )

        webView.loadUrl(BuildConfig.PLAYHOUSE_URL)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            enableImmersiveFullscreen()
            if (::webView.isInitialized) {
                webView.requestFocus()
            }
        }
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (keyCode == KeyEvent.KEYCODE_BACK) {
            handleTvBackPress()
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onResume() {
        super.onResume()
        if (::webView.isInitialized) {
            webView.onResume()
            webView.requestFocus()
        }
    }

    override fun onPause() {
        if (::webView.isInitialized) {
            webView.onPause()
        }
        super.onPause()
    }

    override fun onDestroy() {
        if (::webView.isInitialized) {
            webView.stopLoading()
            webView.destroy()
        }
        super.onDestroy()
    }

    private fun handleTvBackPress() {
        val now = SystemClock.elapsedRealtime()
        if (now - lastBackPressMs <= DOUBLE_BACK_EXIT_WINDOW_MS) {
            finish()
            return
        }
        lastBackPressMs = now

        if (::webView.isInitialized) {
            webView.evaluateJavascript(
                "window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true }));",
                null
            )
        }
    }

    private fun enableImmersiveFullscreen() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        val controller = WindowInsetsControllerCompat(window, window.decorView)
        controller.hide(WindowInsetsCompat.Type.systemBars())
        controller.systemBarsBehavior =
            WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
    }

    private fun createPlayhouseWebViewClient(): WebViewClient {
        val primaryHost = Uri.parse(BuildConfig.PLAYHOUSE_URL).host?.lowercase()

        return object : WebViewClient() {
            override fun shouldOverrideUrlLoading(
                view: WebView,
                request: WebResourceRequest
            ): Boolean {
                val uri = request.url
                val host = uri.host?.lowercase() ?: return false
                val isPlayhouseHost =
                    host == primaryHost || host.endsWith(".github.io")
                if (isPlayhouseHost) {
                    return false
                }
                openExternalLink(uri)
                return true
            }

            override fun onReceivedError(
                view: WebView,
                request: WebResourceRequest,
                error: WebResourceError
            ) {
                if (!request.isForMainFrame) return
                loadOfflineRetryPage(view)
            }
        }
    }

    private fun openExternalLink(uri: Uri) {
        try {
            val intent = Intent(Intent.ACTION_VIEW, uri).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        } catch (_: Exception) {
            // No external browser available on TV; stay safely inside WebView.
        }
    }

    private fun loadOfflineRetryPage(view: WebView) {
        val safeUrl = BuildConfig.PLAYHOUSE_URL
            .replace("\\", "\\\\")
            .replace("'", "\\'")
            .replace("\"", "&quot;")

        val html = """
            <!DOCTYPE html>
            <html lang="en">
            <head>
              <meta charset="utf-8" />
              <meta name="viewport" content="width=device-width, initial-scale=1.0" />
              <title>Playhouse — Waiting for Wi-Fi</title>
              <style>
                * { box-sizing: border-box; }
                body {
                  margin: 0;
                  min-height: 100vh;
                  display: flex;
                  align-items: center;
                  justify-content: center;
                  background: #0F172A;
                  color: #F8FAFC;
                  font-family: system-ui, -apple-system, sans-serif;
                  text-align: center;
                  padding: 32px;
                }
                .card {
                  max-width: 560px;
                  background: #1E293B;
                  border: 2px solid #334155;
                  border-radius: 24px;
                  padding: 40px 44px;
                  box-shadow: 0 24px 60px rgba(0, 0, 0, 0.45);
                }
                h1 {
                  margin: 0 0 12px;
                  font-size: 32px;
                  letter-spacing: 0.06em;
                  color: #FF5A0A;
                }
                p {
                  margin: 0 0 28px;
                  font-size: 18px;
                  line-height: 1.5;
                  color: #CBD5E1;
                }
                button {
                  min-width: 200px;
                  min-height: 58px;
                  padding: 14px 36px;
                  border-radius: 14px;
                  border: 3px solid #FACC15;
                  background: #FF5A0A;
                  color: #FFFFFF;
                  font-size: 20px;
                  font-weight: 700;
                  cursor: pointer;
                  outline: none;
                }
                button:focus, button:hover {
                  background: #FF7326;
                  box-shadow: 0 0 0 6px rgba(250, 204, 21, 0.35);
                }
              </style>
            </head>
            <body>
              <div class="card">
                <h1>PLAYHOUSE</h1>
                <p>Waiting for your TV Wi-Fi connection. Press OK on your remote to retry.</p>
                <button id="retry-btn" autofocus onclick="location.href='$safeUrl'">Retry</button>
              </div>
              <script>
                window.addEventListener('load', function () {
                  var btn = document.getElementById('retry-btn');
                  if (btn) btn.focus();
                });
              </script>
            </body>
            </html>
        """.trimIndent()

        view.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
    }

    companion object {
        private const val DOUBLE_BACK_EXIT_WINDOW_MS = 2000L
    }
}
