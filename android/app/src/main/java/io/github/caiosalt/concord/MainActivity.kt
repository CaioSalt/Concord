package io.github.caiosalt.concord

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.PermissionRequest
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/**
 * Concord para Android: abre o servidor atual do Concord numa WebView.
 * O servidor roda num celular atras de um tunnel cujo endereco muda a cada
 * reinicio; o endereco atual fica no registro TXT de speekflow.duckdns.org
 * (publicado por phone-arm64/publicar-link.sh) e e lido aqui via DNS-over-HTTPS.
 */
class MainActivity : ComponentActivity() {

    companion object {
        private const val NAME = "speekflow.duckdns.org"
        private val VALID = Regex("^https://[a-z0-9-]+\\.trycloudflare\\.com$")
        private val RESOLVERS = listOf(
            "https://dns.google/resolve?name=$NAME&type=TXT",
            "https://cloudflare-dns.com/dns-query?name=$NAME&type=TXT",
        )
        private const val PREFS = "concord"
        private const val KEY_LAST = "lastServer"
    }

    private lateinit var web: WebView
    private lateinit var statusView: LinearLayout
    private lateinit var statusText: TextView
    private lateinit var progress: ProgressBar
    private lateinit var retry: Button

    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var serverUrl: String? = null
    private var connecting = false

    private var pendingPermission: PermissionRequest? = null
    private var fileCallback: ValueCallback<Array<Uri>>? = null

    private val permissionLauncher =
        registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
            val request = pendingPermission ?: return@registerForActivityResult
            pendingPermission = null
            grantAllowed(request)
        }

    private val fileLauncher =
        registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
            fileCallback?.onReceiveValue(
                WebChromeClient.FileChooserParams.parseResult(result.resultCode, result.data)
            )
            fileCallback = null
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        buildUi()
        setupWebView()

        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (web.visibility == View.VISIBLE && web.canGoBack()) web.goBack()
                else moveTaskToBack(true) // mantem o app (e uma call) vivo em segundo plano
            }
        })

        connect()
    }

    override fun onResume() {
        super.onResume()
        // Voltou para o app: se o celular-servidor reiniciou, o link mudou.
        val current = serverUrl ?: return
        if (connecting) return
        io.execute {
            val fresh = resolveServer()
            if (fresh != null && fresh != current && isAlive(fresh)) {
                main.post { open(fresh) }
            }
        }
    }

    // ---------------- interface ----------------

    private fun buildUi() {
        val root = FrameLayout(this).apply { setBackgroundColor(Color.parseColor("#191919")) }

        web = WebView(this).apply { visibility = View.INVISIBLE }
        root.addView(web, FrameLayout.LayoutParams(MATCH, MATCH))

        val dp = resources.displayMetrics.density
        statusView = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding((24 * dp).toInt(), 0, (24 * dp).toInt(), 0)
        }
        statusView.addView(TextView(this).apply {
            text = getString(R.string.app_name)
            textSize = 34f
            setTextColor(Color.WHITE)
            typeface = android.graphics.Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
        })
        progress = ProgressBar(this)
        statusView.addView(progress, LinearLayout.LayoutParams(WRAP, WRAP).apply {
            topMargin = (16 * dp).toInt(); gravity = Gravity.CENTER_HORIZONTAL
        })
        statusText = TextView(this).apply {
            textSize = 15f
            setTextColor(Color.parseColor("#A59DB5"))
            gravity = Gravity.CENTER
        }
        statusView.addView(statusText, LinearLayout.LayoutParams(MATCH, WRAP).apply {
            topMargin = (12 * dp).toInt()
        })
        retry = Button(this).apply {
            text = "Tentar de novo"
            setOnClickListener { connect() }
        }
        statusView.addView(retry, LinearLayout.LayoutParams(WRAP, WRAP).apply {
            topMargin = (16 * dp).toInt(); gravity = Gravity.CENTER_HORIZONTAL
        })
        root.addView(statusView, FrameLayout.LayoutParams(MATCH, MATCH))

        setContentView(root)
    }

    private fun showStatus(searching: Boolean) {
        web.visibility = View.INVISIBLE
        statusView.visibility = View.VISIBLE
        progress.visibility = if (searching) View.VISIBLE else View.GONE
        retry.visibility = if (searching) View.GONE else View.VISIBLE
        statusText.text = if (searching) "Procurando o servidor…"
        else "Não consegui encontrar o servidor.\nEle pode estar reiniciando. Tente de novo em um ou dois minutos."
    }

    // ---------------- WebView ----------------

    @SuppressLint("SetJavaScriptEnabled")
    private fun setupWebView() {
        CookieManager.getInstance().setAcceptCookie(true)
        CookieManager.getInstance().setAcceptThirdPartyCookies(web, true)
        web.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            mediaPlaybackRequiresUserGesture = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            userAgentString = "$userAgentString ConcordAndroid/1.0"
        }

        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                if (isOurUrl(request.url)) return false
                openExternal(request.url)
                return true
            }

            override fun onPageFinished(view: WebView, url: String) {
                if (isOurUrl(Uri.parse(url))) {
                    statusView.visibility = View.GONE
                    web.visibility = View.VISIBLE
                }
            }

            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                if (request.isForMainFrame && !connecting) connect()
            }
        }

        web.webChromeClient = object : WebChromeClient() {
            override fun onPermissionRequest(request: PermissionRequest) {
                if (!isOurUrl(request.origin)) return request.deny()
                val needed = androidPermissionsFor(request.resources).filter {
                    ContextCompat.checkSelfPermission(this@MainActivity, it) != PackageManager.PERMISSION_GRANTED
                }
                if (needed.isEmpty()) grantAllowed(request)
                else {
                    pendingPermission?.deny()
                    pendingPermission = request
                    permissionLauncher.launch(needed.toTypedArray())
                }
            }

            override fun onShowFileChooser(
                view: WebView,
                callback: ValueCallback<Array<Uri>>,
                params: FileChooserParams,
            ): Boolean {
                fileCallback?.onReceiveValue(null)
                fileCallback = callback
                return try {
                    fileLauncher.launch(params.createIntent())
                    true
                } catch (e: Exception) {
                    fileCallback = null
                    false
                }
            }
        }
    }

    private fun androidPermissionsFor(resources: Array<String>): List<String> = resources.mapNotNull {
        when (it) {
            PermissionRequest.RESOURCE_AUDIO_CAPTURE -> Manifest.permission.RECORD_AUDIO
            PermissionRequest.RESOURCE_VIDEO_CAPTURE -> Manifest.permission.CAMERA
            else -> null
        }
    }

    private fun grantAllowed(request: PermissionRequest) {
        val granted = request.resources.filter { res ->
            val perm = androidPermissionsFor(arrayOf(res)).firstOrNull() ?: return@filter false
            ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED
        }
        if (granted.isEmpty()) request.deny() else request.grant(granted.toTypedArray())
    }

    private fun isOurUrl(uri: Uri?): Boolean {
        val server = serverUrl ?: return false
        return uri != null && uri.scheme == "https" && uri.host == Uri.parse(server).host
    }

    private fun openExternal(uri: Uri) {
        if (uri.scheme !in listOf("http", "https", "mailto")) return
        try {
            startActivity(Intent(Intent.ACTION_VIEW, uri))
        } catch (_: Exception) {
        }
    }

    // ---------------- descoberta do servidor ----------------

    private fun connect() {
        if (connecting) return
        connecting = true
        showStatus(searching = true)
        io.execute {
            var url = resolveServer()
            if (url == null || !isAlive(url)) {
                val last = getSharedPreferences(PREFS, MODE_PRIVATE).getString(KEY_LAST, null)
                url = if (last != null && VALID.matches(last) && isAlive(last)) last else null
            }
            main.post {
                connecting = false
                if (url != null) open(url) else showStatus(searching = false)
            }
        }
    }

    private fun open(url: String) {
        serverUrl = url
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString(KEY_LAST, url).apply()
        web.loadUrl(url)
    }

    private fun resolveServer(): String? {
        for (resolver in RESOLVERS) {
            try {
                val body = httpGet(resolver, "application/dns-json") ?: continue
                val answers = JSONObject(body).optJSONArray("Answer") ?: continue
                for (i in 0 until answers.length()) {
                    val value = answers.getJSONObject(i).optString("data")
                        .replace("\"", "").replace("\\", "").trim()
                    if (VALID.matches(value)) return value
                }
            } catch (_: Exception) {
                // tenta o proximo resolvedor
            }
        }
        return null
    }

    private fun isAlive(url: String): Boolean = try {
        val conn = URL("$url/api/").openConnection() as HttpURLConnection
        conn.connectTimeout = 8000
        conn.readTimeout = 8000
        val ok = conn.responseCode == 200
        conn.disconnect()
        ok
    } catch (_: Exception) {
        false
    }

    private fun httpGet(url: String, accept: String): String? {
        val conn = URL(url).openConnection() as HttpURLConnection
        return try {
            conn.connectTimeout = 8000
            conn.readTimeout = 8000
            conn.setRequestProperty("accept", accept)
            if (conn.responseCode != 200) null
            else conn.inputStream.bufferedReader().use { it.readText() }
        } finally {
            conn.disconnect()
        }
    }

    private val MATCH = ViewGroup.LayoutParams.MATCH_PARENT
    private val WRAP = ViewGroup.LayoutParams.WRAP_CONTENT
}
