package app.kode.messenger.ui

import android.annotation.SuppressLint
import android.content.Intent
import android.graphics.Bitmap
import android.webkit.CookieManager
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import kotlinx.coroutines.launch
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.pager.VerticalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Switch
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import android.Manifest
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.core.content.ContextCompat
import androidx.compose.ui.input.pointer.pointerInput
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import app.kode.crypto.Bytes
import app.kode.crypto.FeedVideoCard
import app.kode.crypto.MeetCode
import app.kode.crypto.SocialCodec
import app.kode.messenger.ContactRec
import app.kode.messenger.KodeModel
import app.kode.messenger.MessageRec
import app.kode.messenger.media.VoiceRecorder
import com.google.zxing.BarcodeFormat
import com.journeyapps.barcodescanner.ScanContract
import com.journeyapps.barcodescanner.ScanOptions
import com.google.zxing.qrcode.QRCodeWriter
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

fun kodeScheme(theme: String, accentHex: String) = if (theme == "paper") {
    lightColorScheme(primary = Color(0xFFC81E32), background = Color(0xFFF4F0E8), surface = Color.White)
} else {
    val bg = when (theme) {
        "graphite" -> Color(0xFF1F1F21)
        "slate" -> Color(0xFF1A1F27)
        else -> Color(0xFF060608)
    }
    darkColorScheme(
        primary = Color(android.graphics.Color.parseColor("#$accentHex")),
        background = bg,
        surface = if (theme == "oled") Color(0xFF0E0E10) else Color(0xFF242428),
        onPrimary = Color.White,
        onBackground = Color(0xFFF5F5F5),
        onSurface = Color(0xFFF5F5F5),
    )
}

@Composable
fun KodeRoot(model: KodeModel, onUnlock: () -> Unit) {
    androidx.activity.compose.BackHandler(
        enabled = model.showIdentity || model.showSettings || model.showFeeds || model.showNowPlaying || model.activeChat != null,
    ) {
        when {
            model.showIdentity -> model.showIdentity = false
            model.showSettings -> model.showSettings = false
            model.showNowPlaying -> model.showNowPlaying = false
            model.showFeeds -> model.showFeeds = false
            model.activeChat != null -> model.activeChat = null
        }
    }
    when {
        model.locked -> LockScreen(model, onUnlock)
        !model.settings.guideSeen -> GuideScreen(model)
        !model.settings.onboarded -> OnboardingScreen(model)
        else -> MainTabs(model)
    }
}

@Composable
private fun LockScreen(model: KodeModel, onUnlock: () -> Unit) {
    Column(Modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(model.t("lock.title"), color = MaterialTheme.colorScheme.primary, fontSize = 28.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(16.dp))
        Button(onClick = onUnlock) { Text(model.t("lock.unlock")) }
    }
}

@Composable
private fun GuideScreen(model: KodeModel) {
    var page by remember { mutableIntStateOf(0) }
    val cards = listOf("guide.1", "guide.2", "guide.3")
    Column(Modifier.fillMaxSize().background(Color(0xFF060608)).padding(24.dp)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
            TextButton(onClick = { model.markGuideSeen() }) { Text(model.t("guide.skip"), color = Color.Gray) }
        }
        Spacer(Modifier.weight(1f))
        Text(model.t("${cards[page]}t"), color = Color(0xFFC81E32), fontSize = 28.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(12.dp))
        Text(model.t("${cards[page]}b"), color = Color.White)
        Spacer(Modifier.weight(1f))
        Button(
            onClick = { if (page == 2) model.markGuideSeen() else page += 1 },
            colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFC81E32)),
            modifier = Modifier.fillMaxWidth(),
        ) { Text(if (page == 2) model.t("guide.start") else model.t("guide.next")) }
    }
}

@Composable
private fun OnboardingScreen(model: KodeModel) {
    var name by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.Center) {
        Text("KODE", color = MaterialTheme.colorScheme.primary, fontSize = 36.sp, fontWeight = FontWeight.Bold)
        Text(model.t("onboard.tagline"), color = MaterialTheme.colorScheme.onBackground)
        Spacer(Modifier.height(16.dp))
        Text(model.identity.kodeID, color = MaterialTheme.colorScheme.onBackground)
        OutlinedTextField(name, { name = it }, label = { Text(model.t("onboard.name")) }, modifier = Modifier.fillMaxWidth())
        Spacer(Modifier.height(12.dp))
        Button(onClick = { if (name.isNotBlank()) model.completeOnboarding(name) }, modifier = Modifier.fillMaxWidth()) {
            Text(model.t("onboard.create"))
        }
    }
}

@Composable
private fun MainTabs(model: KodeModel) {
    var chat by remember { mutableStateOf<ContactRec?>(null) }
    val shake = remember { androidx.compose.animation.core.Animatable(0f) }
    LaunchedEffect(model.activeChat) {
        val id = model.activeChat
        chat = id?.let { wanted -> model.contacts.firstOrNull { it.id == wanted } }
    }
    LaunchedEffect(model.nudgeEventID) {
        if (model.nudgeEventID == 0) return@LaunchedEffect
        val steps = listOf(18f, -16f, 14f, -12f, 10f, -8f, 6f, -4f, 2f, 0f)
        for (step in steps) {
            shake.animateTo(step, androidx.compose.animation.core.tween(120))
        }
    }
    Scaffold(
        topBar = {
            if (chat == null && !model.showFeeds) {
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Spacer(Modifier.weight(1f))
                    Text(
                        model.t("tab.identity"),
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier.clickable { model.showIdentity = true },
                    )
                    Spacer(Modifier.weight(1f))
                    TextButton(onClick = { model.showFeeds = true }) { Text("▶") }
                    TextButton(onClick = { model.showNowPlaying = true }) { Text("🎵") }
                    TextButton(onClick = { model.showSettings = true }) { Text("⚙") }
                }
            }
        },
        bottomBar = {
            if (chat == null && !model.showFeeds) {
                NavigationBar(containerColor = MaterialTheme.colorScheme.surface) {
                    listOf(0 to "tab.calls", 1 to "tab.contacts", 2 to "tab.chats").forEach { (index, key) ->
                        NavigationBarItem(
                            selected = model.selectedTab == index,
                            onClick = { model.selectedTab = index },
                            icon = {},
                            label = { Text(model.t(key), fontSize = 11.sp) },
                        )
                    }
                }
            }
        },
    ) { padding ->
        Box(Modifier.padding(padding).offset(x = shake.value.dp).fillMaxSize()) {
            val open = chat
            if (open != null) ChatScreen(model, open) { chat = null; model.activeChat = null }
            else when (model.selectedTab) {
                0 -> CallsScreen(model)
                1 -> ContactsScreen(model) { chat = it; model.activeChat = it.id }
                else -> ChatList(model) { chat = it; model.activeChat = it.id }
            }
            if (model.showFeeds) FeedsScreen(model)
            if (model.showNowPlaying) NowPlayingSheet(model)
            if (model.showSettings) SettingsScreen(model) { model.showSettings = false }
            if (model.showIdentity) IdentityScreen(model) { model.showIdentity = false }
            model.incomingBanner?.let { banner ->
                Text(
                    banner.second,
                    modifier = Modifier.align(Alignment.TopCenter).padding(12.dp).clip(RoundedCornerShape(16.dp))
                        .background(MaterialTheme.colorScheme.surface).clickable {
                            model.openBanner()
                            chat = model.contacts.firstOrNull { it.id == banner.first }
                        }.padding(12.dp),
                )
            }
            model.miniPlayer?.let { card -> MiniPlayer(model, card) }
            model.emojiEffect?.let { EmojiFx(it, model.emojiEventID) { model.emojiEffect = null } }
            model.toast?.let { Text(it, modifier = Modifier.align(Alignment.BottomCenter).padding(16.dp), color = Color.White) }
            model.incomingCall?.let { IncomingCall(model) }
            model.activeCall?.let { ActiveCall(model) }
        }
    }
}

@Composable
private fun ChatList(model: KodeModel, open: (ContactRec) -> Unit) {
    LazyColumn(Modifier.fillMaxSize()) {
        items(model.contacts.filter { !it.archived }) { contact ->
            Column(Modifier.fillMaxWidth().clickable { open(contact) }.padding(16.dp)) {
                Text(contact.shownName, fontWeight = FontWeight.SemiBold)
                Text(model.messages.lastOrNull { it.contactID == contact.id }?.text ?: contact.bio, color = Color.Gray, fontSize = 13.sp)
                NowPlayingLine(model, contact)
            }
        }
    }
}

@Composable
private fun NowPlayingLine(model: KodeModel, contact: ContactRec) {
    val track = contact.nowPlaying?.takeIf { !contact.aboutHidden && it.isFresh } ?: return
    val context = LocalContext.current
    Text(
        track.line,
        color = MaterialTheme.colorScheme.primary,
        fontSize = 12.sp,
        modifier = Modifier.clickable {
            if (track.url.isNotBlank()) context.startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(track.url)))
        },
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ChatScreen(model: KodeModel, contact: ContactRec, back: () -> Unit) {
    var draft by remember { mutableStateOf("") }
    var reply by remember { mutableStateOf<MessageRec?>(null) }
    var playing by remember { mutableStateOf<FeedVideoCard?>(null) }
    val context = LocalContext.current
    val recorder = remember { VoiceRecorder(context) }
    val micPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }
    val photoPicker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) {
            context.contentResolver.openInputStream(uri)?.use { model.sendViewOnce(it.readBytes(), contact) }
        }
    }
    val videoFile = remember { java.io.File(context.cacheDir, "note.mp4") }
    val videoUri = remember {
        androidx.core.content.FileProvider.getUriForFile(context, "app.kode.messenger.files", videoFile)
    }
    val videoCapture = rememberLauncherForActivityResult(ActivityResultContracts.CaptureVideo()) { ok ->
        if (ok && videoFile.exists()) {
            model.sendVideoNote(videoFile.readBytes(), 10_000, true, contact)
        }
    }
    val live = model.contacts.firstOrNull { it.id == contact.id } ?: contact
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            TextButton(onClick = back) { Text("‹") }
            Column(Modifier.weight(1f)) {
                Text(live.shownName, fontWeight = FontWeight.Bold)
                Text(if (live.aboutHidden) "" else live.presence, fontSize = 12.sp, color = Color.Gray)
                NowPlayingLine(model, live)
            }
            TextButton(onClick = { model.startCall(live) }) { Text(model.t("calls.call")) }
        }
        LazyColumn(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            items(model.messages.filter { it.contactID == live.id }) { message ->
                MessageBubble(model, message, onReply = { reply = message }, onReact = { model.react(message, it) }, onOpenFeed = { playing = it })
            }
        }
        reply?.let { Text("${model.t("chat.reply")}: ${it.text}", modifier = Modifier.padding(horizontal = 12.dp), color = Color.Gray) }
        var showEmoji by remember { mutableStateOf(false) }
        if (!model.radioMode) {
            OutlinedTextField(draft, { draft = it }, modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp), placeholder = { Text(model.t("chat.placeholder")) })
        } else {
            Text(
                model.t("chat.hold"),
                modifier = Modifier.fillMaxWidth().padding(8.dp).pointerInput(live.id) {
                    detectTapGestures(onPress = {
                        val started = System.currentTimeMillis()
                        micPermission.launch(android.Manifest.permission.RECORD_AUDIO)
                        runCatching { recorder.start() }
                        val released = tryAwaitRelease()
                        val bytes = recorder.stop()
                        if (released && System.currentTimeMillis() - started > 400 && bytes.isNotEmpty()) {
                            model.sendVoice(bytes, live)
                        }
                    })
                },
                color = MaterialTheme.colorScheme.primary,
            )
        }
        Row(Modifier.padding(8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TextButton(onClick = { showEmoji = !showEmoji }) { Text("☺") }
            TextButton(onClick = { photoPicker.launch("image/*") }) { Text("Foto") }
            TextButton(onClick = { videoCapture.launch(videoUri) }) { Text("Video") }
            TextButton(onClick = { model.sendNudge(live) }) { Text("📳") }
            TextButton(onClick = { model.radioMode = !model.radioMode }) { Text("📻") }
            Spacer(Modifier.weight(1f))
            Box(
                Modifier.size(36.dp).clip(CircleShape).background(Color(0xFFC81E32)).clickable {
                    model.sendText(draft, live, reply?.id)
                    draft = ""; reply = null
                },
                contentAlignment = Alignment.Center,
            ) { Text("➤", color = Color.White) }
        }
        if (showEmoji) {
            val emojis = listOf("😀","😂","😍","😘","💋","😡","🤬","💦","💧","❄️","⛄","🎄","🎅","🌧️","☔","👍","❤️")
            Row(Modifier.fillMaxWidth().padding(8.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                emojis.take(8).forEach { emoji ->
                    Text(emoji, fontSize = 22.sp, modifier = Modifier.clickable { draft += emoji; showEmoji = false })
                }
            }
            Row(Modifier.fillMaxWidth().padding(8.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                emojis.drop(8).forEach { emoji ->
                    Text(emoji, fontSize = 22.sp, modifier = Modifier.clickable { draft += emoji; showEmoji = false })
                }
            }
        }
    }
    playing?.let { FeedPlayer(it) { playing = null } }
}

@Composable
private fun MessageBubble(model: KodeModel, message: MessageRec, onReply: () -> Unit, onReact: (String) -> Unit, onOpenFeed: (FeedVideoCard) -> Unit) {
    val time = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(message.createdAt))
    val ticks = when (message.status) { "delivered", "read" -> "✓✓"; "sent" -> "✓"; else -> "…" }
    Column(
        Modifier.fillMaxWidth().padding(vertical = 4.dp).pointerInput(message.id) {
            detectTapGestures(onLongPress = { onReact("❤️"); onReply() })
        },
        horizontalAlignment = if (message.outgoing) Alignment.End else Alignment.Start,
    ) {
        message.replyTo?.let { Text("↩", fontSize = 11.sp, color = Color.Gray) }
        when (message.kind) {
            "feedVideo" -> {
                val card = message.payloadJSON?.let { runCatching { SocialCodec.decodeFeed(it.toByteArray()) }.getOrNull() }
                Column(Modifier.clip(RoundedCornerShape(16.dp)).background(MaterialTheme.colorScheme.surface).clickable { card?.let(onOpenFeed) }.padding(10.dp)) {
                    Text(card?.title ?: message.text, fontWeight = FontWeight.SemiBold)
                    Text(card?.author ?: "", color = Color.Gray, fontSize = 12.sp)
                    Text("▶", color = MaterialTheme.colorScheme.primary)
                }
            }
            "voice" -> VoiceBubble(model, message)
            "videoNote" -> VideoNoteBubble(message)
            "viewOnce", "viewOnceVideo" -> {
                val label = when {
                    message.viewOnceOpened -> model.t("viewonce.gone")
                    message.outgoing -> model.t("viewonce.wait")
                    else -> message.text
                }
                Text(
                    label,
                    modifier = Modifier.clip(RoundedCornerShape(16.dp)).background(MaterialTheme.colorScheme.primary.copy(alpha = 0.2f)).clickable(enabled = !message.outgoing && !message.viewOnceOpened) {
                        model.openViewOnce(message)
                    }.padding(12.dp),
                )
            }
            else -> Text(
                message.text,
                modifier = Modifier.clip(RoundedCornerShape(16.dp)).background(if (message.outgoing) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surface).padding(12.dp),
                color = if (message.outgoing) Color.White else MaterialTheme.colorScheme.onSurface,
            )
        }
        Text("$time ${if (message.outgoing) ticks else ""}", fontSize = 11.sp, color = Color.Gray)
        message.reaction?.let { Text(it) }
    }
}

@Composable
private fun FeedsScreen(model: KodeModel) {
    var category by remember { mutableStateOf("all") }
    var source by remember { mutableStateOf("") }
    var share by remember { mutableStateOf<FeedVideoCard?>(null) }
    var skipToast by remember { mutableStateOf(false) }
    val pager = rememberPagerState { model.feeds.size.coerceAtLeast(1) }
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    LaunchedEffect(category, model.settings.feedRegion) { model.loadFeeds(category) }
    Column(Modifier.fillMaxSize().background(Color.Black).padding(top = 12.dp, bottom = 12.dp)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            TextButton(onClick = {
                model.feeds.getOrNull(pager.currentPage)?.let { model.miniPlayer = it }
                model.showFeeds = false
            }) { Text("Kapat", color = Color.White) }
            Text(model.t("tab.feeds"), color = Color.White, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            TextButton(onClick = { model.updateSettings { it.copy(feedRegion = "TR") }; model.loadFeeds(category) }) { Text("TR", color = Color.White) }
            TextButton(onClick = { model.updateSettings { it.copy(feedRegion = "GLOBAL") }; model.loadFeeds(category) }) { Text("Global", color = Color.White) }
        }
        Row(Modifier.padding(8.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            listOf("all", "tech", "comedy", "music", "science", "sports").forEach { key ->
                Text(key, color = if (category == key) Color(0xFFC81E32) else Color.White, modifier = Modifier.clickable { category = key }.padding(6.dp))
            }
        }
        Row(Modifier.padding(horizontal = 8.dp)) {
            OutlinedTextField(source, { source = it }, modifier = Modifier.weight(1f), placeholder = { Text(model.t("feeds.add")) })
            TextButton(onClick = { model.addFeedSource(source) }) { Text(model.t("feeds.add")) }
        }
        if (model.feeds.isEmpty()) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Text(model.t("feeds.empty"), color = Color.White) }
        } else {
            VerticalPager(pager, Modifier.fillMaxSize().padding(horizontal = 12.dp, vertical = 8.dp)) { page ->
                val card = model.feeds[page]
                Box(Modifier.fillMaxSize().clip(RoundedCornerShape(18.dp))) {
                    FeedPlayer(card, onFailure = {
                        skipToast = true
                        scope.launch {
                            val next = (page + 1).coerceAtMost(model.feeds.lastIndex)
                            pager.animateScrollToPage(next)
                            kotlinx.coroutines.delay(2000)
                            skipToast = false
                        }
                    }) {}
                    Row(
                        Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(start = 16.dp, end = 16.dp, bottom = 24.dp),
                        verticalAlignment = Alignment.Bottom,
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text(card.title, color = Color.White, fontWeight = FontWeight.Bold, maxLines = 2)
                            Text(card.author, color = Color.LightGray)
                        }
                        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            FeedAction(label = if (model.settings.language == "en") "Send" else "Gönder", crimson = true) { share = card }
                            val context = LocalContext.current
                            FeedAction(label = sourceLabel(card.source), crimson = false) {
                                context.startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(card.videoUrl)))
                            }
                            FeedAction(label = "PiP", crimson = false) {
                                model.miniPlayer = card
                                model.showFeeds = false
                            }
                        }
                    }
                }
            }
        }
        if (skipToast) {
            Text("Bu video bölgede oynatılamıyor, sonrakine geçiliyor", color = Color.White, modifier = Modifier.padding(12.dp))
        }
    }
    share?.let { card ->
        Column(Modifier.fillMaxSize().background(Color(0xEE060608)).padding(16.dp)) {
            model.contacts.forEach { contact ->
                Text(contact.shownName, modifier = Modifier.fillMaxWidth().clickable { model.sendFeed(card, contact); share = null }.padding(12.dp), color = Color.White)
            }
            TextButton(onClick = { share = null }) { Text("Kapat") }
        }
    }
}

@SuppressLint("SetJavaScriptEnabled")
@Composable
private fun FeedPlayer(card: FeedVideoCard, onFailure: () -> Unit = {}, onClose: () -> Unit) {
    val direct = card.videoUrl.contains(".mp4") || card.videoUrl.contains(".m3u8")
    if (direct) {
        AndroidView(factory = { context ->
            android.widget.VideoView(context).apply {
                setVideoPath(card.videoUrl)
                setOnPreparedListener { it.start() }
                setOnErrorListener { _, _, _ ->
                    onFailure()
                    true
                }
            }
        }, modifier = Modifier.fillMaxSize())
    } else {
        AndroidView(factory = { context ->
            CookieManager.getInstance().setAcceptCookie(false)
            WebView(context).apply {
                settings.javaScriptEnabled = true
                settings.domStorageEnabled = false
                webViewClient = object : WebViewClient() {
                    override fun onReceivedError(view: WebView?, request: android.webkit.WebResourceRequest?, error: android.webkit.WebResourceError?) {
                        onFailure()
                    }
                }
                CookieManager.getInstance().removeAllCookies(null)
                settings.mediaPlaybackRequiresUserGesture = false
                val player = card.playerUrl.ifBlank {
                    if (card.source == "youtube") "https://kode-relay.apps.grok.bot/v1/feeds/player?v=${card.videoId}" else card.embedUrl
                }
                loadUrl(player, mapOf("Referer" to "https://kode-relay.apps.grok.bot/"))
            }
        }, modifier = Modifier.fillMaxSize())
    }
    TextButton(onClick = onClose) { Text(" ") }
}

private fun sourceLabel(source: String) = when (source) {
    "dailymotion" -> "Dailymotion"
    "archive" -> "Archive.org"
    "peertube" -> "PeerTube"
    else -> "YouTube"
}

@Composable
private fun FeedAction(label: String, crimson: Boolean, onClick: () -> Unit) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clickable(onClick = onClick)) {
        Box(
            Modifier.size(46.dp).clip(CircleShape).background(if (crimson) Color(0xFFC81E32) else Color.White.copy(alpha = 0.18f)),
            contentAlignment = Alignment.Center,
        ) {
            Text(if (crimson) "➤" else "▶", color = Color.White)
        }
        Text(label, color = Color.White, fontSize = 11.sp)
    }
}

@Composable
private fun CallsScreen(model: KodeModel) {
    Column(Modifier.fillMaxSize().padding(16.dp)) {
        Text(model.t("tab.calls"), fontSize = 22.sp, fontWeight = FontWeight.Bold)
        model.calls.forEach { call ->
            Text("${call.contactName} · ${if (call.missed) "cevapsız" else "tamam"}", modifier = Modifier.padding(vertical = 8.dp))
        }
        model.contacts.forEach { contact ->
            TextButton(onClick = { model.startCall(contact) }) { Text("${model.t("calls.call")} ${contact.shownName}") }
        }
    }
}

@Composable
private fun IncomingCall(model: KodeModel) {
    Column(Modifier.fillMaxSize().background(Color(0xEE060608)).padding(24.dp), verticalArrangement = Arrangement.Center) {
        Text(model.incomingCall?.contactName ?: "", color = Color.White, fontSize = 24.sp)
        Button(onClick = { model.answerCall() }) { Text("Yanıtla") }
        TextButton(onClick = { model.declineCall() }) { Text("Reddet") }
    }
}

@Composable
private fun ActiveCall(model: KodeModel) {
    if (model.callPhase != "active" && model.callPhase != "ringing") return
    val context = LocalContext.current
    var showRoutes by remember { mutableStateOf(false) }
    val cameraPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        model.toggleCallCamera(granted)
    }
    Box(Modifier.fillMaxSize().background(Color(0xEE060608))) {
        Column(Modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.Center) {
            model.remoteCallJPEG?.let { bytes ->
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.let { bitmap ->
                    Image(bitmap.asImageBitmap(), contentDescription = "Uzak kamera", modifier = Modifier.fillMaxWidth().height(240.dp).clip(RoundedCornerShape(18.dp)))
                }
            }
            Text(model.activeCall?.contactName ?: "", color = Color.White, fontSize = 24.sp)
            Text(if (model.callPhase == "ringing") "Aranıyor..." else model.callPhase, color = Color.Gray)
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                TextButton(onClick = { model.updateCallMuted(!model.callMuted) }) { Text(if (model.callMuted) "Sessiz açık" else "Sessiz", color = Color.White) }
                TextButton(onClick = {
                    val granted = ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
                    if (model.callCameraOn || granted) model.toggleCallCamera(true) else cameraPermission.launch(Manifest.permission.CAMERA)
                }) { Text(if (model.callCameraOn) "Kamera açık" else "Kamera", color = Color.White) }
                TextButton(onClick = { showRoutes = true }) { Text("Hoparlör / Ses Çıkışı", color = Color.White) }
            }
            Button(onClick = { model.hangup() }) { Text(model.t("calls.hangup")) }
        }
        if (model.callCameraOn) {
            AndroidView(
                factory = { ctx ->
                    android.view.TextureView(ctx).also { view ->
                        model.callCamera.attachPreview(view)
                    }
                },
                modifier = Modifier.align(Alignment.TopEnd).padding(16.dp).size(108.dp, 152.dp).clip(RoundedCornerShape(16.dp)),
            )
        }
        if (showRoutes) {
            androidx.compose.material3.AlertDialog(
                onDismissRequest = { showRoutes = false },
                title = { Text("Ses çıkışı") },
                text = {
                    Column {
                        TextButton(onClick = { model.updateCallSpeaker(false); model.updateCallBluetooth(false); showRoutes = false }) { Text("Ahize") }
                        TextButton(onClick = { model.updateCallSpeaker(true); showRoutes = false }) { Text("Hoparlör") }
                        TextButton(onClick = { model.updateCallBluetooth(true); showRoutes = false }) { Text("Bluetooth / AirPods") }
                    }
                },
                confirmButton = { TextButton(onClick = { showRoutes = false }) { Text("Kapat") } },
            )
        }
    }
}

@Composable
private fun ContactsScreen(model: KodeModel, open: (ContactRec) -> Unit) {
    var code by remember { mutableStateOf("") }
    var detail by remember { mutableStateOf<ContactRec?>(null) }
    val scanner = rememberLauncherForActivityResult(ScanContract()) { result ->
        result.contents?.let { model.joinMeet(it) }
    }
    Column(Modifier.fillMaxSize().padding(16.dp).verticalScroll(rememberScrollState())) {
        Text(model.t("contacts.meet"), fontWeight = FontWeight.Bold)
        Text(model.meetCode, fontSize = 22.sp, color = MaterialTheme.colorScheme.primary)
        QrImage(MeetCode.qrPayload(model.meetCode))
        OutlinedTextField(code, { code = it }, label = { Text(model.t("contacts.meet")) }, modifier = Modifier.fillMaxWidth())
        Row {
            Button(onClick = { model.joinMeet(code) }) { Text("Ekle") }
            TextButton(onClick = {
                scanner.launch(ScanOptions().setDesiredBarcodeFormats(ScanOptions.QR_CODE).setBeepEnabled(false).setOrientationLocked(true))
            }) { Text(model.t("contacts.scan")) }
        }
        model.contacts.forEach { contact ->
            val dismiss = rememberSwipeToDismissBoxState(confirmValueChange = { value ->
                if (value == SwipeToDismissBoxValue.EndToStart) {
                    model.deleteContact(contact)
                    true
                } else false
            })
            SwipeToDismissBox(state = dismiss, backgroundContent = {
                Box(Modifier.fillMaxSize().background(Color(0xFFC81E32)).padding(16.dp), contentAlignment = Alignment.CenterEnd) {
                    Text("Sil", color = Color.White)
                }
            }) {
                Row(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.background).clickable { detail = contact }.padding(vertical = 10.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                    Column {
                        Text(contact.shownName)
                        NowPlayingLine(model, contact)
                    }
                }
            }
        }
    }
    detail?.let { contact ->
        Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(16.dp)) {
            Text(contact.shownName, fontSize = 22.sp, fontWeight = FontWeight.Bold)
            Text(if (contact.aboutHidden) "" else "${contact.presence} · ${contact.bio}")
            NowPlayingLine(model, contact)
            Button(onClick = { open(contact); detail = null }) { Text(model.t("tab.chats")) }
            TextButton(onClick = { model.clearChat(contact) }) { Text("Sohbeti temizle") }
            TextButton(onClick = { model.setArchived(contact, !contact.archived) }) { Text("Arşivle") }
            TextButton(onClick = { model.setBlocked(contact, !contact.blocked) }) { Text("Engelle") }
            TextButton(onClick = { detail = null }) { Text("Kapat") }
        }
    }
}

@Composable
private fun VoiceBubble(model: KodeModel, message: MessageRec) {
    val context = LocalContext.current
    var rate by remember { mutableStateOf(1f) }
    Row(
        Modifier.clip(RoundedCornerShape(16.dp)).background(MaterialTheme.colorScheme.surface).padding(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text("▮▮▮▮▮▮", color = MaterialTheme.colorScheme.primary, modifier = Modifier.clickable {
            val bytes = message.mediaB64?.let { Bytes.unb64(it) } ?: return@clickable
            val file = java.io.File(context.cacheDir, "play-${message.id}.m4a")
            file.writeBytes(bytes)
            val player = android.media.MediaPlayer()
            player.setDataSource(file.absolutePath)
            player.playbackParams = player.playbackParams.setSpeed(rate)
            player.setOnCompletionListener { it.release() }
            player.prepare()
            player.start()
        })
        Spacer(Modifier.width(8.dp))
        Text(model.t("chat.voice"))
        TextButton(onClick = {
            rate = when (rate) {
                1f -> 1.5f
                1.5f -> 2f
                else -> 1f
            }
        }) { Text(if (rate == 1.5f) "1.5×" else "${rate.toInt()}×") }
    }
}

@Composable
private fun VideoNoteBubble(message: MessageRec) {
    val context = LocalContext.current
    Box(
        Modifier.size(160.dp).clip(CircleShape).background(Color.Black).clickable {
            val bytes = message.mediaB64?.let { Bytes.unb64(it) } ?: return@clickable
            val file = java.io.File(context.cacheDir, "play-${message.id}.mp4")
            file.writeBytes(bytes)
            val view = android.widget.VideoView(context)
            view.setVideoPath(file.absolutePath)
            view.start()
        },
        contentAlignment = Alignment.Center,
    ) {
        Text("▶", color = Color.White, fontSize = 28.sp)
    }
}

@Composable
private fun QrImage(payload: String) {
    val bitmap = remember(payload) {
        val matrix = QRCodeWriter().encode(payload, BarcodeFormat.QR_CODE, 512, 512)
        Bitmap.createBitmap(512, 512, Bitmap.Config.RGB_565).also { bmp ->
            for (x in 0 until 512) for (y in 0 until 512) {
                bmp.setPixel(x, y, if (matrix[x, y]) android.graphics.Color.BLACK else android.graphics.Color.WHITE)
            }
        }
    }
    AndroidView(factory = { android.widget.ImageView(it).apply { setImageBitmap(bitmap) } }, modifier = Modifier.size(180.dp).padding(8.dp))
}

@Composable
private fun IdentityScreen(model: KodeModel, onClose: () -> Unit) {
    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(16.dp).verticalScroll(rememberScrollState())) {
        TextButton(onClick = onClose) { Text("‹ Geri") }
        Text(model.t("tab.identity"), fontSize = 22.sp, fontWeight = FontWeight.Bold)
        Text(model.settings.displayName, fontWeight = FontWeight.SemiBold)
        Text(model.identity.kodeID, color = Color.Gray)
        Text(model.meetCode, color = MaterialTheme.colorScheme.primary, fontSize = 20.sp)
        QrImage(app.kode.crypto.MeetCode.qrPayload(model.meetCode))
        TextButton(onClick = onClose) { Text("Kapat") }
    }
}

@Composable
private fun SettingsScreen(model: KodeModel, onClose: () -> Unit = {}) {
    var title by remember { mutableStateOf("") }
    var artist by remember { mutableStateOf("") }
    var link by remember { mutableStateOf("") }
    var showGuide by remember { mutableStateOf(false) }
    if (showGuide) {
        GuideScreen(model)
        return
    }
    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(16.dp).verticalScroll(rememberScrollState())) {
        TextButton(onClick = onClose) { Text("Kapat") }
        Text(model.settings.displayName, fontSize = 22.sp, fontWeight = FontWeight.Bold)
        Text(model.identity.kodeID, color = Color.Gray)
        OutlinedTextField(model.settings.bio, { value -> model.updateSettings { it.copy(bio = value) } }, label = { Text(model.t("profile.bio")) })
        Row {
            listOf("available", "online", "busy", "invisible").forEach { presence ->
                TextButton(onClick = { model.updateSettings { it.copy(presence = presence) } }) { Text(model.t("presence.$presence")) }
            }
        }
        Text(model.t("nowplaying.title"), fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 12.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(model.t("nowplaying.hide"), modifier = Modifier.weight(1f))
            Switch(model.settings.hideNowPlaying, { value -> model.updateSettings { it.copy(hideNowPlaying = value) } })
        }
        OutlinedTextField(model.settings.lastFmUser, { value -> model.updateSettings { it.copy(lastFmUser = value, nowPlayingSource = "lastfm") } }, label = { Text("Last.fm") })
        OutlinedTextField(title, { title = it }, label = { Text("Şarkı") })
        OutlinedTextField(artist, { artist = it }, label = { Text("Sanatçı") })
        OutlinedTextField(link, { link = it }, label = { Text("Link") })
        Button(onClick = { model.shareManualTrack(title, artist, link) }) { Text("Manuel paylaş") }
        TextButton(onClick = { model.shareLink(link) }) { Text("Linkten paylaş") }
        model.nowPlaying?.let { Text(it.line, color = MaterialTheme.colorScheme.primary) }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Biyometrik kilit", modifier = Modifier.weight(1f))
            Switch(model.settings.biometricLock, { value -> model.updateSettings { it.copy(biometricLock = value) } })
        }
        Row {
            TextButton(onClick = { model.updateSettings { it.copy(language = "tr") } }) { Text("Türkçe") }
            TextButton(onClick = { model.updateSettings { it.copy(language = "en") } }) { Text("English") }
        }
        Row {
            listOf("oled", "graphite", "slate", "paper").forEach { theme ->
                TextButton(onClick = { model.updateSettings { it.copy(theme = theme) } }) { Text(theme) }
            }
        }
        TextButton(onClick = { showGuide = true }) { Text(model.t("settings.guide")) }
        TextButton(onClick = onClose) { Text("Kapat") }
        Button(
            onClick = { model.destroyAccount() },
            colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFC81E32)),
            modifier = Modifier.fillMaxWidth().padding(top = 16.dp),
        ) { Text(model.t("settings.destroy")) }
    }
}

@Composable
private fun NowPlayingSheet(model: KodeModel) {
    var title by remember { mutableStateOf("") }
    var artist by remember { mutableStateOf("") }
    var link by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(16.dp).verticalScroll(rememberScrollState())) {
        TextButton(onClick = { model.showNowPlaying = false }) { Text("Kapat") }
        Text(model.t("nowplaying.title"), fontWeight = FontWeight.Bold, fontSize = 22.sp)
        OutlinedTextField(model.settings.lastFmUser, { value -> model.updateSettings { it.copy(lastFmUser = value, nowPlayingSource = "lastfm") } }, label = { Text("Last.fm") }, modifier = Modifier.fillMaxWidth())
        Button(onClick = { model.refreshLastFm() }) { Text("Last.fm yenile") }
        OutlinedTextField(title, { title = it }, label = { Text("Şarkı") }, modifier = Modifier.fillMaxWidth())
        OutlinedTextField(artist, { artist = it }, label = { Text("Sanatçı") }, modifier = Modifier.fillMaxWidth())
        OutlinedTextField(link, { link = it }, label = { Text("Link") }, modifier = Modifier.fillMaxWidth())
        Button(onClick = { model.shareManualTrack(title, artist, link) }) { Text("Manuel paylaş") }
        TextButton(onClick = { model.shareLink(link) }) { Text("Linkten paylaş") }
        model.nowPlaying?.let { Text(it.line, color = MaterialTheme.colorScheme.primary) }
    }
}

@Composable
private fun BoxScope.MiniPlayer(model: KodeModel, card: FeedVideoCard) {
    var offsetX by remember { mutableStateOf(0f) }
    var offsetY by remember { mutableStateOf(0f) }
    Column(
        Modifier.align(Alignment.BottomEnd).padding(16.dp).offset { androidx.compose.ui.unit.IntOffset(offsetX.toInt(), offsetY.toInt()) }
            .width(168.dp).clip(RoundedCornerShape(14.dp)).background(Color.Black)
            .pointerInput(card.videoId) {
                detectDragGestures { change, drag ->
                    change.consume()
                    offsetX += drag.x
                    offsetY += drag.y
                }
            },
    ) {
        Box(Modifier.height(96.dp).fillMaxWidth()) { FeedPlayer(card) {} }
        Row(Modifier.fillMaxWidth().padding(8.dp), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Aç", color = Color.White, modifier = Modifier.clickable { model.showFeeds = true; model.miniPlayer = null })
            Text("Kapat", color = Color.White, modifier = Modifier.clickable { model.miniPlayer = null })
        }
    }
}

@Composable
private fun EmojiFx(effect: String, trigger: Int, onDone: () -> Unit) {
    LaunchedEffect(trigger) {
        kotlinx.coroutines.delay(2400)
        onDone()
    }
    val glyph = when (effect) {
        "kiss" -> "💋"
        "winter" -> "❄️"
        "christmas" -> "🎄"
        else -> ""
    }
    Canvas(Modifier.fillMaxSize()) {
        val t = (trigger % 7 + 1) / 7f
        when (effect) {
            "splash", "rain" -> {
                for (i in 0 until 24) {
                    val x = size.width * ((i * 37) % 100) / 100f
                    val y = (size.height * ((i * 19) % 100) / 100f + t * 80f) % size.height
                    drawCircle(Color(0xAA4FC3F7), radius = 6f, center = Offset(x, y))
                }
            }
            "shatter" -> {
                val origin = Offset(size.width / 2, size.height / 2)
                for (i in 0 until 16) {
                    val angle = i / 16f * Math.PI.toFloat() * 2
                    drawLine(Color.White, origin, Offset(origin.x + kotlin.math.cos(angle) * 280f, origin.y + kotlin.math.sin(angle) * 280f), strokeWidth = 2f)
                }
            }
            else -> {
                for (i in 0 until 10) {
                    drawContext.canvas.nativeCanvas.drawText(
                        glyph,
                        size.width * (i % 5) / 5f,
                        size.height - i * 40f,
                        android.graphics.Paint().apply { textSize = 64f },
                    )
                }
            }
        }
    }
}
