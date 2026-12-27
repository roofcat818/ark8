package app.kode.messenger.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.webkit.CookieManager
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.VideoView
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.pager.VerticalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Chat
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Phone
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import app.kode.crypto.Bytes
import app.kode.crypto.FeedVideoCard
import app.kode.crypto.MeetCode
import app.kode.crypto.SocialCodec
import app.kode.messenger.ContactRec
import app.kode.messenger.GifItem
import app.kode.messenger.KodeModel
import app.kode.messenger.MessageRec
import app.kode.messenger.media.VoiceRecorder
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import com.journeyapps.barcodescanner.ScanContract
import com.journeyapps.barcodescanner.ScanOptions
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private val CardShape = RoundedCornerShape(18.dp)
private val OnlineGreen = Color(0xFF2ECC71)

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
        surface = if (theme == "oled") Color(0xFF121218) else Color(0xFF242428),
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
    Column(
        Modifier.fillMaxSize().background(Color(0xFF060608)).padding(24.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(model.t("lock.title"), color = MaterialTheme.colorScheme.primary, fontSize = 28.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(16.dp))
        Button(onClick = onUnlock) { Text(model.t("lock.unlock"), color = Color.White) }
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
    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(24.dp), verticalArrangement = Arrangement.Center) {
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
    val accent = MaterialTheme.colorScheme.primary
    LaunchedEffect(model.activeChat) {
        val id = model.activeChat
        chat = id?.let { wanted -> model.contacts.firstOrNull { it.id == wanted } }
        chat?.let { model.markChatRead(it) }
    }
    LaunchedEffect(model.nudgeEventID) {
        if (model.nudgeEventID == 0) return@LaunchedEffect
        val steps = listOf(18f, -16f, 14f, -12f, 10f, -8f, 6f, -4f, 2f, 0f)
        for (step in steps) {
            shake.animateTo(step, androidx.compose.animation.core.tween(120))
        }
    }
    val overlayOpen = chat != null || model.showFeeds
    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        topBar = {
            if (!overlayOpen) {
                Row(
                    Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.background).padding(horizontal = 12.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (model.selectedTab == 0) {
                        IconButton(onClick = { model.clearCalls() }) {
                            Icon(Icons.Filled.Delete, contentDescription = "Temizle", tint = accent)
                        }
                    } else {
                        Spacer(Modifier.width(40.dp))
                    }
                    Spacer(Modifier.weight(1f))
                    Text(
                        "KODE",
                        color = MaterialTheme.colorScheme.onBackground,
                        fontWeight = FontWeight.Bold,
                        letterSpacing = 1.4.sp,
                        modifier = Modifier
                            .clip(RoundedCornerShape(20.dp))
                            .background(Color.White.copy(alpha = 0.08f))
                            .border(0.6.dp, Color.White.copy(alpha = 0.18f), RoundedCornerShape(20.dp))
                            .clickable { model.showIdentity = true }
                            .padding(horizontal = 14.dp, vertical = 6.dp),
                    )
                    Spacer(Modifier.weight(1f))
                    IconButton(onClick = { model.showFeeds = true }) {
                        Icon(Icons.Filled.PlayArrow, contentDescription = model.t("tab.feeds"), tint = accent)
                    }
                    IconButton(onClick = { model.showNowPlaying = true }) {
                        Icon(Icons.Filled.MusicNote, contentDescription = model.t("nowplaying.title"), tint = accent)
                    }
                    IconButton(onClick = { model.showSettings = true }) {
                        Icon(Icons.Filled.Settings, contentDescription = model.t("tab.settings"), tint = accent)
                    }
                }
            }
        },
        bottomBar = {
            if (!overlayOpen) {
                NavigationBar(containerColor = MaterialTheme.colorScheme.surface) {
                    listOf(
                        Triple(0, "tab.calls", Icons.Filled.Phone),
                        Triple(1, "tab.contacts", Icons.Filled.Person),
                        Triple(2, "tab.chats", Icons.AutoMirrored.Filled.Chat),
                    ).forEach { (index, key, icon) ->
                        NavigationBarItem(
                            selected = model.selectedTab == index,
                            onClick = {
                                chat = null
                                model.selectTab(index)
                            },
                            icon = {
                                Icon(icon, contentDescription = model.t(key))
                            },
                            label = { Text(model.t(key), fontSize = 11.sp) },
                            colors = NavigationBarItemDefaults.colors(
                                selectedIconColor = accent,
                                selectedTextColor = accent,
                                indicatorColor = accent.copy(alpha = 0.18f),
                                unselectedIconColor = Color(0xFFB0B0B8),
                                unselectedTextColor = Color(0xFFB0B0B8),
                            ),
                        )
                    }
                }
            }
        },
    ) { padding ->
        Box(Modifier.padding(padding).offset(x = shake.value.dp).fillMaxSize().background(MaterialTheme.colorScheme.background)) {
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
                    color = Color.White,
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
private fun EmptyStateCard(title: String, body: String, cta: String? = null, onCta: (() -> Unit)? = null) {
    Column(
        Modifier.fillMaxSize().background(Color(0xFF060608)).padding(24.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Column(
            Modifier.fillMaxWidth().clip(CardShape).background(Color(0xFF121218)).padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(title, color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
            Spacer(Modifier.height(8.dp))
            Text(body, color = Color(0xFFB0B0B8), fontSize = 14.sp, textAlign = TextAlign.Center)
            if (cta != null && onCta != null) {
                Spacer(Modifier.height(16.dp))
                Button(onClick = onCta, colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFC81E32))) {
                    Text(cta, color = Color.White)
                }
            }
        }
    }
}

@Composable
private fun ChatList(model: KodeModel, open: (ContactRec) -> Unit) {
    val chats = model.contacts.filter { !it.archived }
    if (chats.isEmpty()) {
        EmptyStateCard(
            title = model.t("chats.empty"),
            body = model.t("guide.2b"),
            cta = model.t("chats.empty.cta"),
        ) { model.selectTab(1) }
        return
    }
    LazyColumn(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(horizontal = 12.dp, vertical = 8.dp)) {
        items(chats) { contact ->
            val unread = model.unreadCount(contact)
            Row(
                Modifier.fillMaxWidth().padding(vertical = 4.dp).clip(CardShape).background(Color(0xFF121218))
                    .clickable { open(contact) }.padding(12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                ContactAvatar(contact)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(contact.shownName, color = Color.White, fontWeight = FontWeight.SemiBold)
                    Text(
                        model.messages.lastOrNull { it.contactID == contact.id }?.text ?: contact.bio,
                        color = Color(0xFFB0B0B8),
                        fontSize = 13.sp,
                        maxLines = 1,
                    )
                    NowPlayingLine(model, contact)
                }
                if (unread > 0) {
                    Box(
                        Modifier.size(22.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primary),
                        contentAlignment = Alignment.Center,
                    ) { Text("$unread", color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold) }
                }
            }
        }
    }
}

@Composable
private fun ContactAvatar(contact: ContactRec, size: Int = 44) {
    Box(Modifier.size(size.dp)) {
        Box(
            Modifier.fillMaxSize().clip(CircleShape).background(Color(0xFF1C1C24)),
            contentAlignment = Alignment.Center,
        ) {
            Text(contact.shownName.take(1).uppercase(), color = Color.White, fontWeight = FontWeight.Bold)
        }
        if (!contact.aboutHidden && (contact.presence == "online" || contact.presence == "available")) {
            Box(
                Modifier.align(Alignment.BottomEnd).size(12.dp).clip(CircleShape)
                    .background(OnlineGreen).border(2.dp, Color(0xFF121218), CircleShape),
            )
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
    var showEmoji by remember { mutableStateOf(false) }
    var showGIF by remember { mutableStateOf(false) }
    var gifs by remember { mutableStateOf<List<GifItem>>(emptyList()) }
    val context = LocalContext.current
    val recorder = remember { VoiceRecorder(context) }
    val scope = rememberCoroutineScope()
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
    val thread = model.messages.filter { it.contactID == live.id }
    LaunchedEffect(live.id) { model.markChatRead(live) }
    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
        Row(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.surface).padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("<", color = Color.White, fontSize = 22.sp, modifier = Modifier.clickable(onClick = back).padding(8.dp))
            ContactAvatar(live, 36)
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(live.shownName, color = Color.White, fontWeight = FontWeight.Bold)
                Text(if (live.aboutHidden) "" else live.presence, fontSize = 12.sp, color = Color(0xFFB0B0B8))
                NowPlayingLine(model, live)
            }
            IconButton(onClick = { model.startCall(live) }) {
                Icon(Icons.Filled.Phone, contentDescription = model.t("calls.call"), tint = MaterialTheme.colorScheme.primary)
            }
        }
        Text(
            model.t("chat.e2ee"),
            color = Color(0xFFB0B0B8),
            fontSize = 11.sp,
            modifier = Modifier.align(Alignment.CenterHorizontally).padding(vertical = 8.dp)
                .clip(RoundedCornerShape(20.dp)).background(Color(0xFF121218)).padding(horizontal = 12.dp, vertical = 6.dp),
        )
        LazyColumn(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            itemsIndexed(thread) { index, message ->
                if (index == 0 || message.createdAt - thread[index - 1].createdAt >= 15 * 60 * 1000) {
                    Text(
                        SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(message.createdAt)),
                        color = Color(0xFFB0B0B8),
                        fontSize = 11.sp,
                        modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp),
                        textAlign = TextAlign.Center,
                    )
                }
                MessageBubble(model, message, onReply = { reply = message }, onReact = { model.react(message, it) }, onOpenFeed = { playing = it })
            }
        }
        reply?.let { Text("${model.t("chat.reply")}: ${it.text}", modifier = Modifier.padding(horizontal = 12.dp), color = Color.Gray) }
        if (!model.radioMode) {
            OutlinedTextField(draft, { draft = it }, modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp), placeholder = { Text(model.t("chat.placeholder")) })
        } else {
            Text(
                model.t("chat.hold"),
                modifier = Modifier.fillMaxWidth().padding(8.dp).pointerInput(live.id) {
                    detectTapGestures(onPress = {
                        val started = System.currentTimeMillis()
                        micPermission.launch(Manifest.permission.RECORD_AUDIO)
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
            ComposerChip("☺") { showEmoji = !showEmoji; showGIF = false }
            ComposerChip("GIF") {
                showGIF = !showGIF
                showEmoji = false
                if (showGIF) scope.launch { gifs = model.fetchGIFs("") }
            }
            ComposerChip("Foto") { photoPicker.launch("image/*") }
            TactileButton(model.t("chat.nudge"), filled = true) { model.sendNudge(live) }
            TactileButton(model.t("chat.radio"), filled = model.radioMode) { model.radioMode = !model.radioMode }
            Spacer(Modifier.weight(1f))
            Box(
                Modifier.size(40.dp).clip(CircleShape).background(Color(0xFFC81E32)).clickable {
                    model.sendText(draft, live, reply?.id)
                    draft = ""; reply = null
                },
                contentAlignment = Alignment.Center,
            ) { Text("➤", color = Color.White) }
        }
        if (showEmoji) EmojiDrawer { emoji ->
            draft += emoji
            showEmoji = false
        }
        if (showGIF) GifDrawer(gifs) { gif ->
            model.sendGIF(gif, live)
            showGIF = false
        }
    }
    playing?.let { FeedPlayer(it, isActive = true) { playing = null } }
}

@Composable
private fun ComposerChip(label: String, onClick: () -> Unit) {
    Box(
        Modifier.height(40.dp).clip(RoundedCornerShape(20.dp)).background(Color.White.copy(alpha = 0.08f)).clickable(onClick = onClick).padding(horizontal = 10.dp),
        contentAlignment = Alignment.Center,
    ) { Text(label, color = Color.White, fontSize = 13.sp) }
}

@Composable
private fun TactileButton(label: String, filled: Boolean, onClick: () -> Unit) {
    Box(
        Modifier.height(40.dp).clip(RoundedCornerShape(20.dp))
            .background(if (filled) Color(0xFFC81E32) else Color.White.copy(alpha = 0.08f))
            .clickable(onClick = onClick).padding(horizontal = 12.dp),
        contentAlignment = Alignment.Center,
    ) { Text(label, color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold) }
}

@Composable
private fun EmojiDrawer(onPick: (String) -> Unit) {
    val effects = listOf("❤️", "💔", "💦", "💋", "😡", "❄️", "🎄", "🌧️", "😍", "😘", "🤬", "💧", "⛄", "🎅", "☔")
    val rest = listOf("😀", "😂", "👍", "🔥", "🎉", "🙏", "😎", "🥳", "😢", "🤔", "👏", "💯")
    Column(Modifier.fillMaxWidth().background(Color(0xFF121218)).padding(8.dp)) {
        Text("Efektli Emojiler", color = Color(0xFFB0B0B8), fontSize = 12.sp)
        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            effects.take(8).forEach { emoji ->
                Text(emoji, fontSize = 24.sp, modifier = Modifier.clickable { onPick(emoji) })
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            (effects.drop(8) + rest).take(10).forEach { emoji ->
                Text(emoji, fontSize = 22.sp, modifier = Modifier.clickable { onPick(emoji) })
            }
        }
    }
}

@Composable
private fun GifDrawer(items: List<GifItem>, onPick: (GifItem) -> Unit) {
    LazyVerticalGrid(columns = GridCells.Fixed(3), modifier = Modifier.fillMaxWidth().height(220.dp).background(Color(0xFF121218)).padding(8.dp)) {
        items(items, key = { it.id }) { gif ->
            Text(
                gif.title.ifBlank { "GIF" },
                color = Color.White,
                fontSize = 12.sp,
                modifier = Modifier.padding(4.dp).clip(RoundedCornerShape(10.dp)).background(Color(0xFF1C1C24)).clickable { onPick(gif) }.padding(10.dp),
            )
        }
    }
}

@Composable
private fun MessageBubble(model: KodeModel, message: MessageRec, onReply: () -> Unit, onReact: (String) -> Unit, onOpenFeed: (FeedVideoCard) -> Unit) {
    val time = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(message.createdAt))
    val ticks = when (message.status) { "delivered", "read" -> "✓✓"; "sent" -> "✓"; "failed" -> "!"; else -> "…" }
    val jumbo = message.kind == "text" && isJumbo(message.text)
    Column(
        Modifier.fillMaxWidth().padding(vertical = 4.dp).pointerInput(message.id) {
            detectTapGestures(onLongPress = { onReact("❤️"); onReply() })
        },
        horizontalAlignment = if (message.outgoing) Alignment.End else Alignment.Start,
    ) {
        message.replyTo?.let { Text("↩", fontSize = 11.sp, color = Color.Gray) }
        when {
            message.kind == "feedVideo" -> {
                val card = message.payloadJSON?.let { runCatching { SocialCodec.decodeFeed(it.toByteArray()) }.getOrNull() }
                Column(Modifier.clip(RoundedCornerShape(16.dp)).background(MaterialTheme.colorScheme.surface).clickable { card?.let(onOpenFeed) }.padding(10.dp)) {
                    Text(card?.title ?: message.text, color = Color.White, fontWeight = FontWeight.SemiBold)
                    Text(card?.author ?: "", color = Color.Gray, fontSize = 12.sp)
                    Text("▶", color = MaterialTheme.colorScheme.primary)
                }
            }
            message.kind == "voice" -> VoiceBubble(model, message)
            message.kind == "videoNote" -> VideoNoteBubble(message)
            message.kind == "viewOnce" || message.kind == "viewOnceVideo" -> {
                val label = when {
                    message.viewOnceOpened -> model.t("viewonce.gone")
                    message.outgoing -> model.t("viewonce.wait")
                    else -> message.text
                }
                Text(
                    label,
                    color = Color.White,
                    modifier = Modifier.clip(RoundedCornerShape(16.dp)).background(MaterialTheme.colorScheme.primary.copy(alpha = 0.2f)).clickable(enabled = !message.outgoing && !message.viewOnceOpened) {
                        model.openViewOnce(message)
                    }.padding(12.dp),
                )
            }
            jumbo -> Text(message.text, fontSize = 46.sp, color = Color.White)
            else -> Text(
                message.text,
                modifier = Modifier.clip(RoundedCornerShape(16.dp)).background(if (message.outgoing) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surface).padding(12.dp),
                color = Color.White,
            )
        }
        Text(
            "$time ${if (message.outgoing) ticks else ""}",
            fontSize = 11.sp,
            color = Color.Gray,
            modifier = Modifier.clickable(enabled = message.status == "failed") { model.retryFailed(message) },
        )
        message.reaction?.let { Text(it) }
    }
}

private fun isJumbo(text: String): Boolean {
    val trimmed = text.trim()
    if (trimmed.isEmpty()) return false
    val glyphs = trimmed.replace(" ", "")
    if (glyphs.length > 8) return false
    return glyphs.all { ch -> Character.getType(ch) == Character.OTHER_SYMBOL.toInt() || ch.code > 1000 }
}

@Composable
private fun FeedsScreen(model: KodeModel) {
    var category by remember { mutableStateOf("all") }
    var source by remember { mutableStateOf("") }
    var share by remember { mutableStateOf<FeedVideoCard?>(null) }
    var skipToast by remember { mutableStateOf(false) }
    val pager = rememberPagerState { model.feeds.size.coerceAtLeast(1) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(category, model.settings.feedRegion) { model.loadFeeds(category) }
    DisposableEffect(Unit) {
        onDispose { FeedPlayback.stopAll() }
    }
    Column(Modifier.fillMaxSize().background(Color.Black).padding(top = 12.dp, bottom = 12.dp)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            TextButton(onClick = {
                FeedPlayback.stopAll()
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
            OutlinedTextField(source, { source = it }, modifier = Modifier.weight(1f), placeholder = { Text(model.t("feeds.add"), color = Color.Gray) })
            TextButton(onClick = { model.addFeedSource(source) }) { Text(model.t("feeds.add"), color = Color.White) }
        }
        if (model.feeds.isEmpty()) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Text(model.t("feeds.empty"), color = Color.White) }
        } else {
            VerticalPager(pager, Modifier.fillMaxSize().padding(horizontal = 12.dp, vertical = 8.dp)) { page ->
                val card = model.feeds[page]
                Box(Modifier.fillMaxSize().clip(RoundedCornerShape(18.dp))) {
                    if (page == pager.currentPage) {
                        FeedPlayer(card, isActive = true, onFailure = {
                            skipToast = true
                            scope.launch {
                                val next = (page + 1).coerceAtMost(model.feeds.lastIndex)
                                pager.animateScrollToPage(next)
                                kotlinx.coroutines.delay(2000)
                                skipToast = false
                            }
                        }) {}
                    } else {
                        Box(Modifier.fillMaxSize().background(Color.Black))
                    }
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
                                FeedPlayback.stopAll()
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

object FeedPlayback {
    private val players = mutableListOf<VideoView>()
    private val webs = mutableListOf<WebView>()
    fun track(view: VideoView) { players.add(view) }
    fun track(view: WebView) { webs.add(view) }
    fun stopAll() {
        players.forEach { runCatching { it.pause(); it.stopPlayback() } }
        webs.forEach { view ->
            runCatching {
                view.onPause()
                view.evaluateJavascript("document.querySelectorAll('video,audio').forEach(m=>{m.pause();m.muted=true});", null)
            }
        }
        players.clear()
        webs.clear()
    }
}

@SuppressLint("SetJavaScriptEnabled")
@Composable
private fun FeedPlayer(card: FeedVideoCard, isActive: Boolean = true, onFailure: () -> Unit = {}, onClose: () -> Unit) {
    val direct = card.videoUrl.contains(".mp4") || card.videoUrl.contains(".m3u8")
    if (direct) {
        AndroidView(factory = { context ->
            VideoView(context).apply {
                setVideoPath(card.videoUrl)
                setOnPreparedListener { if (isActive) it.start() }
                setOnErrorListener { _, _, _ ->
                    onFailure()
                    true
                }
                FeedPlayback.track(this)
            }
        }, update = { view ->
            if (isActive) view.start() else view.pause()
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
                FeedPlayback.track(this)
            }
        }, update = { view ->
            if (isActive) view.onResume() else {
                view.onPause()
                view.evaluateJavascript("document.querySelectorAll('video,audio').forEach(m=>{m.pause();m.muted=true});", null)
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
    var missedOnly by remember { mutableStateOf(false) }
    val rows = if (missedOnly) model.calls.filter { it.missed } else model.calls
    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(16.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TactileButton(if (model.settings.language == "en") "All" else "Tümü", filled = !missedOnly) { missedOnly = false }
            TactileButton(if (model.settings.language == "en") "Missed" else "Cevapsız", filled = missedOnly) { missedOnly = true }
        }
        Spacer(Modifier.height(12.dp))
        if (rows.isEmpty()) {
            EmptyStateCard(model.t("calls.empty"), model.t("tab.calls"))
        } else {
            LazyColumn {
                items(rows) { call ->
                    Row(
                        Modifier.fillMaxWidth().padding(vertical = 4.dp).clip(CardShape).background(Color(0xFF121218)).padding(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text(call.contactName, color = Color.White, fontWeight = FontWeight.SemiBold)
                            Text(if (call.missed) "Cevapsız" else if (call.outgoing) "Giden" else "Gelen", color = Color(0xFFB0B0B8), fontSize = 12.sp)
                        }
                        TextButton(onClick = {
                            model.contacts.firstOrNull { it.id == call.contactID }?.let { model.startCall(it) }
                        }) { Text(model.t("calls.call"), color = MaterialTheme.colorScheme.primary) }
                    }
                }
            }
        }
        model.contacts.forEach { contact ->
            TextButton(onClick = { model.startCall(contact) }) { Text("${model.t("calls.call")} ${contact.shownName}", color = Color.White) }
        }
    }
}

@Composable
private fun IncomingCall(model: KodeModel) {
    Column(Modifier.fillMaxSize().background(Color(0xEE060608)).padding(24.dp), verticalArrangement = Arrangement.Center) {
        Text(model.incomingCall?.contactName ?: "", color = Color.White, fontSize = 24.sp)
        Button(onClick = { model.answerCall() }) { Text("Yanıtla") }
        TextButton(onClick = { model.declineCall() }) { Text("Reddet", color = Color.White) }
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
        Column(Modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
            if (model.remoteWebRTCVideo && model.remoteVideoTrack != null) {
                AndroidView(
                    factory = { ctx ->
                        org.webrtc.SurfaceViewRenderer(ctx).also { renderer ->
                            model.webrtc.attachRemote(renderer, model.remoteVideoTrack)
                        }
                    },
                    modifier = Modifier.fillMaxWidth().height(240.dp).clip(RoundedCornerShape(18.dp)),
                    update = { renderer -> model.webrtc.attachRemote(renderer, model.remoteVideoTrack) },
                )
            } else {
                model.remoteCallJPEG?.let { bytes ->
                    BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.let { bitmap ->
                        Image(bitmap.asImageBitmap(), contentDescription = "Uzak kamera", modifier = Modifier.fillMaxWidth().height(240.dp).clip(RoundedCornerShape(18.dp)))
                    }
                }
            }
            Text(model.activeCall?.contactName ?: "", color = Color.White, fontSize = 24.sp)
            Text(if (model.callPhase == "ringing") "Aranıyor..." else "Uçtan uca şifreli ses", color = Color.Gray)
            if (model.callPhase == "active" && model.callPathStatus.isNotBlank()) {
                Text(model.callPathStatus, color = Color(0xFFB0B0B8), fontSize = 13.sp)
            }
            Spacer(Modifier.height(24.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                CallToggle("Sessiz", model.callMuted) { model.updateCallMuted(!model.callMuted) }
                CallToggle("Kamera", model.callCameraOn) {
                    val granted = ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
                    if (model.callCameraOn || granted) model.toggleCallCamera(true) else cameraPermission.launch(Manifest.permission.CAMERA)
                }
                CallToggle("Hoparlör", model.callSpeaker) { showRoutes = true }
            }
            Spacer(Modifier.height(24.dp))
            Button(onClick = { model.hangup() }, colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFC81E32))) {
                Text(model.t("calls.hangup"), color = Color.White)
            }
        }
        if (model.callCameraOn) {
            if (model.localVideoTrack != null) {
                AndroidView(
                    factory = { ctx ->
                        org.webrtc.SurfaceViewRenderer(ctx).also { renderer ->
                            model.webrtc.attachRemote(renderer, model.localVideoTrack)
                        }
                    },
                    modifier = Modifier.align(Alignment.TopEnd).padding(16.dp).size(108.dp, 152.dp).clip(RoundedCornerShape(16.dp)),
                    update = { renderer -> model.webrtc.attachRemote(renderer, model.localVideoTrack) },
                )
            } else {
                AndroidView(
                    factory = { ctx ->
                        android.view.TextureView(ctx).also { view ->
                            model.callCamera.attachPreview(view)
                        }
                    },
                    modifier = Modifier.align(Alignment.TopEnd).padding(16.dp).size(108.dp, 152.dp).clip(RoundedCornerShape(16.dp)),
                )
            }
        }
        if (showRoutes) {
            androidx.compose.material3.AlertDialog(
                onDismissRequest = { showRoutes = false },
                title = { Text("Ses çıkışı") },
                text = {
                    Column {
                        TextButton(onClick = { model.updateCallSpeaker(false); model.updateCallBluetooth(false); showRoutes = false }) { Text("Ahize") }
                        TextButton(onClick = { model.updateCallSpeaker(true); showRoutes = false }) { Text("Hoparlör") }
                        TextButton(onClick = { model.updateCallBluetooth(true); showRoutes = false }) { Text("Bluetooth") }
                    }
                },
                confirmButton = { TextButton(onClick = { showRoutes = false }) { Text("Kapat") } },
            )
        }
    }
}

@Composable
private fun CallToggle(label: String, on: Boolean, onClick: () -> Unit) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clickable(onClick = onClick)) {
        Box(
            Modifier.size(56.dp).clip(CircleShape).background(if (on) Color(0xFFC81E32).copy(alpha = 0.35f) else Color(0xFF121218)),
            contentAlignment = Alignment.Center,
        ) { Text(label.take(1), color = Color.White, fontWeight = FontWeight.Bold) }
        Text(label, color = Color.White, fontSize = 12.sp)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ContactsScreen(model: KodeModel, open: (ContactRec) -> Unit) {
    var code by remember { mutableStateOf("") }
    var detail by remember { mutableStateOf<ContactRec?>(null) }
    val scanner = rememberLauncherForActivityResult(ScanContract()) { result ->
        result.contents?.let { model.joinMeet(it) }
    }
    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(16.dp).verticalScroll(rememberScrollState())) {
        Column(Modifier.fillMaxWidth().clip(CardShape).background(Color(0xFF121218)).padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text("Dead-Drop", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 18.sp)
            Text(model.t("contacts.meet"), color = Color(0xFFB0B0B8), fontSize = 12.sp)
            Text(model.meetCode, fontSize = 22.sp, color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.Bold)
            QrImage(MeetCode.qrPayload(model.meetCode))
            OutlinedTextField(code, { code = it }, label = { Text(model.t("contacts.meet")) }, modifier = Modifier.fillMaxWidth())
            Row {
                Button(onClick = { model.joinMeet(code) }) { Text("Ekle") }
                TextButton(onClick = {
                    scanner.launch(ScanOptions().setDesiredBarcodeFormats(ScanOptions.QR_CODE).setBeepEnabled(false).setOrientationLocked(true))
                }) { Text(model.t("contacts.scan"), color = Color.White) }
            }
        }
        Spacer(Modifier.height(12.dp))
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
                Row(
                    Modifier.fillMaxWidth().clip(CardShape).background(Color(0xFF121218)).clickable { detail = contact }.padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    ContactAvatar(contact)
                    Spacer(Modifier.width(12.dp))
                    Column {
                        Text(contact.shownName, color = Color.White, fontWeight = FontWeight.SemiBold)
                        Text(if (contact.aboutHidden) "" else contact.bio.ifBlank { model.t("profile.bio") }, color = Color(0xFFB0B0B8), fontSize = 13.sp)
                        NowPlayingLine(model, contact)
                    }
                }
            }
        }
    }
    detail?.let { contact ->
        Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(16.dp)) {
            Text(contact.shownName, color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.Bold)
            Text(if (contact.aboutHidden) "" else "${contact.presence} · ${contact.bio}", color = Color(0xFFB0B0B8))
            NowPlayingLine(model, contact)
            Button(onClick = { open(contact); detail = null }) { Text(model.t("tab.chats")) }
            TextButton(onClick = { model.clearChat(contact) }) { Text("Sohbeti temizle", color = Color.White) }
            TextButton(onClick = { model.setArchived(contact, !contact.archived) }) { Text("Arşivle", color = Color.White) }
            TextButton(onClick = { model.setBlocked(contact, !contact.blocked) }) { Text("Engelle", color = Color.White) }
            TextButton(onClick = { detail = null }) { Text("Kapat", color = Color.White) }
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
        Text(model.t("chat.voice"), color = Color.White)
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
            val view = VideoView(context)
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
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            TextButton(onClick = onClose) { Text("‹ Geri", color = Color.White) }
            TextButton(onClick = onClose) { Text("Kapat", color = Color.White) }
        }
        Text(model.t("tab.identity"), color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.Bold)
        Text(model.settings.displayName, color = Color.White, fontWeight = FontWeight.SemiBold)
        Text(model.identity.kodeID, color = Color.Gray)
        Text(model.meetCode, color = MaterialTheme.colorScheme.primary, fontSize = 20.sp)
        QrImage(MeetCode.qrPayload(model.meetCode))
    }
}

@Composable
private fun SettingsScreen(model: KodeModel, onClose: () -> Unit = {}) {
    var showGuide by remember { mutableStateOf(false) }
    if (showGuide) {
        GuideScreen(model)
        return
    }
    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(16.dp).verticalScroll(rememberScrollState())) {
        TextButton(onClick = onClose) { Text("Kapat", color = Color.White) }
        Text(model.settings.displayName, color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.Bold)
        Text(model.identity.kodeID, color = Color.Gray)
        OutlinedTextField(model.settings.bio, { value -> model.updateSettings { it.copy(bio = value) } }, label = { Text(model.t("profile.bio")) })
        Row {
            listOf("available", "online", "busy", "invisible").forEach { presence ->
                TextButton(onClick = { model.updateSettings { it.copy(presence = presence) } }) { Text(model.t("presence.$presence")) }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Biyometrik kilit", color = Color.White, modifier = Modifier.weight(1f))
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
        TextButton(onClick = { showGuide = true }) { Text(model.t("settings.guide"), color = Color.White) }
        TextButton(onClick = onClose) { Text("Kapat", color = Color.White) }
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
        TextButton(onClick = { model.showNowPlaying = false }) { Text("Kapat", color = Color.White) }
        Text(model.t("nowplaying.title"), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 22.sp)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(model.t("nowplaying.hide"), color = Color.White, modifier = Modifier.weight(1f))
            Switch(model.settings.hideNowPlaying, { value -> model.updateSettings { it.copy(hideNowPlaying = value) } })
        }
        OutlinedTextField(model.settings.lastFmUser, { value -> model.updateSettings { it.copy(lastFmUser = value, nowPlayingSource = "lastfm") } }, label = { Text("Last.fm") }, modifier = Modifier.fillMaxWidth())
        Button(onClick = { model.refreshLastFm() }) { Text("Last.fm yenile") }
        OutlinedTextField(title, { title = it }, label = { Text("Şarkı") }, modifier = Modifier.fillMaxWidth())
        OutlinedTextField(artist, { artist = it }, label = { Text("Sanatçı") }, modifier = Modifier.fillMaxWidth())
        OutlinedTextField(link, { link = it }, label = { Text("Link") }, modifier = Modifier.fillMaxWidth())
        Button(onClick = { model.shareManualTrack(title, artist, link) }) { Text("Manuel paylaş") }
        TextButton(onClick = { model.shareLink(link) }) { Text("Linkten paylaş", color = Color.White) }
        model.nowPlaying?.let { Text(it.line, color = MaterialTheme.colorScheme.primary) }
        TextButton(onClick = {
            model.onLocalNowPlaying(null)
        }) { Text("Durdur", color = Color.White) }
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
        Box(Modifier.height(96.dp).fillMaxWidth()) { FeedPlayer(card, isActive = true) {} }
        Row(Modifier.fillMaxWidth().padding(8.dp), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Aç", color = Color.White, modifier = Modifier.clickable { model.showFeeds = true; model.miniPlayer = null })
            Text("Kapat", color = Color.White, modifier = Modifier.clickable { FeedPlayback.stopAll(); model.miniPlayer = null })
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
