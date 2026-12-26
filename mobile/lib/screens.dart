import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'app_state.dart';
import 'avatar_view.dart';
import 'composer_sheets.dart';
import 'crypto/crypto.dart';
import 'l10n/ark8_l10n.dart';
import 'l10n/locale_resolve.dart';
import 'media_view.dart';
import 'models.dart';
import 'services/media_io.dart';
import 'services/nearby_native.dart';
import 'sticker_view.dart';
import 'theme.dart';
import 'wink_view.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.state});
  final AppState state;
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pin = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Ark8Wordmark(size: 42),
            const SizedBox(height: 8),
            Text(l10n.t('tagline'), style: const TextStyle(color: Ark8Theme.muted)),
            const SizedBox(height: 28),
            TextField(
              controller: _pin,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(hintText: l10n.t('appPinHint')),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => widget.state.unlock(pin: _pin.text),
              child: Text(l10n.t('unlock')),
            ),
            TextButton(
              onPressed: () => widget.state.unlock(),
              child: Text(l10n.t('useBiometrics')),
            ),
          ],
        ),
      ),
    );
  }
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.state});
  final AppState state;
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final relay = TextEditingController(text: 'http://127.0.0.1:8443');
  final invite = TextEditingController(text: 'ARK8-INVITE');
  bool busy = false;
  String? error;
  late String selectedCharacter;

  @override
  void initState() {
    super.initState();
    selectedCharacter = widget.state.pendingCharacterId;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ListView(
            children: [
              const Ark8Wordmark(size: 40),
              const SizedBox(height: 8),
              Text(
                l10n.t('onboardingBlurb'),
                style: const TextStyle(color: Ark8Theme.muted, height: 1.4),
              ),
              const SizedBox(height: 20),
              Text(l10n.t('chooseCharacter'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(l10n.t('characterHint'), style: const TextStyle(color: Ark8Theme.muted, fontSize: 12)),
              const SizedBox(height: 12),
              CharacterPickerGrid(
                selectedId: selectedCharacter,
                onSelected: (id) {
                  setState(() => selectedCharacter = id);
                  widget.state.pendingCharacterId = id;
                },
              ),
              const SizedBox(height: 16),
              TextField(controller: relay, decoration: InputDecoration(labelText: l10n.t('relayUrl'))),
              const SizedBox(height: 12),
              TextField(controller: invite, decoration: InputDecoration(labelText: l10n.t('inviteCode'))),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: const TextStyle(color: Ark8Theme.danger)),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          setState(() {
                            busy = true;
                            error = null;
                          });
                          try {
                            await widget.state.completeOnboarding(
                              relayUrl: relay.text.trim(),
                              inviteCode: invite.text.trim(),
                              characterId: selectedCharacter,
                            );
                          } catch (e) {
                            setState(() => error = e.toString());
                          } finally {
                            if (mounted) setState(() => busy = false);
                          }
                        },
                  child: Text(busy ? l10n.t('forgingIdentity') : l10n.t('createPin')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CharacterPickerGrid extends StatelessWidget {
  const CharacterPickerGrid({super.key, required this.selectedId, required this.onSelected});
  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 0.78,
      children: [
        for (final character in ark8Characters)
          InkWell(
            onTap: () => onSelected(character.id),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Ark8Theme.surface,
                border: Border.all(
                  color: selectedId == character.id ? Ark8Theme.phosphor : Ark8Theme.line,
                  width: 1,
                ),
              ),
              child: Column(
                children: [
                  Ark8Avatar(
                    characterId: character.id,
                    size: 48,
                    glow: selectedId == character.id,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    character.codename,
                    style: Ark8Theme.mono.copyWith(fontSize: 10, color: Ark8Theme.phosphor),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final threads = state.threads;
    return Scaffold(
      appBar: AppBar(
        title: const Ark8Wordmark(),
        actions: [
          IconButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => IdentityScreen(state: state))),
            icon: const Icon(Icons.qr_code_2),
          ),
          IconButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsScreen(state: state))),
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: Ark8Theme.green,
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddContactScreen(state: state))),
        child: const Icon(Icons.person_add_alt_1, color: Colors.black),
      ),
      body: Column(
        children: [
          if (state.identity != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: PinCard(state: state),
            ),
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(state.error!, style: const TextStyle(color: Ark8Theme.phosphor, fontSize: 12)),
            ),
          Expanded(
            child: threads.isEmpty
                ? Center(child: Text(l10n.t('noChats'), style: const TextStyle(color: Ark8Theme.muted)))
                : ListView.separated(
                    itemCount: threads.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final chat = threads[i];
                      final contact = state.vault.contacts[chat.pin];
                      return ListTile(
                        leading: Ark8Avatar(characterId: state.characterFor(chat.pin), size: 40),
                        title: Text(
                          contact?.label ?? chat.pin,
                          style: contact?.displayName == null ? Ark8Theme.mono : null,
                        ),
                        subtitle: Text(
                          _preview(l10n, chat.last),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Ark8Theme.muted),
                        ),
                        trailing: Text(
                          chat.last?.outgoing == true ? _status(chat.last!.status) : '',
                          style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.bold),
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => ChatScreen(state: state, pin: chat.pin)),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  String _status(String status) {
    if (status == 'read') return 'R';
    if (status == 'delivered') return 'D';
    return '';
  }

  String _preview(Ark8L10n l10n, ChatMessage? last) {
    if (last == null) return l10n.t('encryptedChat');
    if (last.kind == 'sticker') return stickerLabel(last.body);
    if (last.kind == 'gif') return l10n.t('gif');
    if (last.kind == 'voice_note') return l10n.t('voiceNote');
    if (last.kind == 'photo') return last.viewOnceSpent ? l10n.t('viewOnceOpened') : l10n.t('photo');
    if (last.kind == 'video') return last.viewOnceSpent ? l10n.t('viewOnceOpened') : l10n.t('video');
    if (last.kind == 'wink') return l10n.winkName(last.body);
    return last.body;
  }
}

class PinCard extends StatelessWidget {
  const PinCard({super.key, required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final id = state.identity!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Ark8Theme.surface,
        borderRadius: BorderRadius.circular(2),
        border: Border.all(color: Ark8Theme.line, width: 1),
      ),
      child: Row(
        children: [
          QrImageView(
            data: identityQr(id),
            size: 84,
            backgroundColor: Colors.white,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.t('yourPin'), style: const TextStyle(color: Ark8Theme.muted, letterSpacing: 1.4, fontSize: 11)),
                const SizedBox(height: 6),
                Text(id.pin, style: Ark8Theme.mono.copyWith(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 1.8)),
                const SizedBox(height: 4),
                Text(l10n.t('sharePin'), style: const TextStyle(color: Ark8Theme.muted, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Ark8Avatar(characterId: state.characterId, size: 44),
        ],
      ),
    );
  }
}

class IdentityScreen extends StatelessWidget {
  const IdentityScreen({super.key, required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('ark8Pin'))),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            PinCard(state: state),
            const SizedBox(height: 24),
            Text(l10n.t('scanOrType'), style: const TextStyle(color: Ark8Theme.muted)),
          ],
        ),
      ),
    );
  }
}

class AddContactScreen extends StatefulWidget {
  const AddContactScreen({super.key, required this.state});
  final AppState state;
  @override
  State<AddContactScreen> createState() => _AddContactScreenState();
}

class _AddContactScreenState extends State<AddContactScreen> {
  final pin = TextEditingController();
  String? error;
  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('addContact'))),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            TextField(
              controller: pin,
              textCapitalization: TextCapitalization.characters,
              style: Ark8Theme.mono,
              decoration: const InputDecoration(hintText: '7K4M-9X2P'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.state.addContactFromPin(pin.text);
                  if (context.mounted) Navigator.pop(context);
                } catch (e) {
                  setState(() => error = e.toString());
                }
              },
              child: Text(l10n.t('addByPin')),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 240,
              child: MobileScanner(
                onDetect: (capture) async {
                  final raw = capture.barcodes.first.rawValue;
                  if (raw == null) return;
                  try {
                    await widget.state.addContactFromQr(raw);
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    setState(() => error = e.toString());
                  }
                },
              ),
            ),
            if (error != null) Text(error!, style: const TextStyle(color: Ark8Theme.danger)),
          ],
        ),
      ),
    );
  }
}

/// Chat header: contact character + saved name stay screen-centered.
/// Encrypted voice/video call actions sit on the trailing edge. No last-seen.
class ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ChatAppBar({
    super.key,
    required this.characterId,
    required this.label,
    required this.onVoice,
    required this.onVideo,
    required this.onMenu,
    required this.menuItems,
  });

  final String characterId;
  final String label;
  final VoidCallback onVoice;
  final VoidCallback onVideo;
  final ValueChanged<String> onMenu;
  final List<PopupMenuEntry<String>> menuItems;

  @override
  Size get preferredSize => const Size.fromHeight(78);

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return AppBar(
      centerTitle: true,
      toolbarHeight: 78,
      titleSpacing: 0,
      leading: IconButton(
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        onPressed: () => Navigator.maybePop(context),
        icon: const Icon(Icons.arrow_back),
      ),
      title: const SizedBox.shrink(),
      flexibleSpace: SafeArea(
        child: Center(
          child: Column(
            key: const ValueKey('chat-header-identity'),
            mainAxisSize: MainAxisSize.min,
            children: [
              Ark8Avatar(characterId: characterId, size: 32),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Ark8Theme.mono.copyWith(fontSize: 13, letterSpacing: 1.1),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        PopupMenuButton<String>(
          onSelected: onMenu,
          itemBuilder: (_) => menuItems,
        ),
        IconButton(
          key: const ValueKey('chat-header-voice'),
          tooltip: l10n.t('voiceCall'),
          onPressed: onVoice,
          icon: const Icon(Icons.call, color: Ark8Theme.phosphor),
        ),
        IconButton(
          key: const ValueKey('chat-header-video'),
          tooltip: l10n.t('videoCall'),
          onPressed: onVideo,
          icon: const Icon(Icons.videocam, color: Ark8Theme.phosphor),
        ),
      ],
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.state, required this.pin});
  final AppState state;
  final String pin;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with SingleTickerProviderStateMixin {
  final input = TextEditingController();
  final mediaIo = MediaIo();
  bool _recordingVoice = false;
  late final AnimationController _shake;
  Timer? _countdown;
  int _seenNudge = 0;
  int _seenWink = 0;
  String? _overlayWink;
  String? _overlayCharacter;

  static final _composerActionStyle = TextButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    minimumSize: Size.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    widget.state.addListener(_onState);
    widget.state.activeChatPin = widget.pin;
    widget.state.markChatRead(widget.pin);
    _seenNudge = widget.state.nudgeNonce;
    _seenWink = widget.state.winkNonce;
    _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final chat = widget.state.vault.chats[widget.pin];
      final mediaTick = chat?.messages.any((m) => m.consumedAt != null) ?? false;
      if (chat?.lateOpenWipeAt != null || mediaTick) {
        widget.state.vault.purge();
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    widget.state.removeListener(_onState);
    if (widget.state.activeChatPin == widget.pin) widget.state.activeChatPin = null;
    _countdown?.cancel();
    _shake.dispose();
    input.dispose();
    super.dispose();
  }

  void _onState() {
    if (!mounted) return;
    if (widget.state.lastNudgePin == widget.pin && widget.state.nudgeNonce != _seenNudge) {
      _seenNudge = widget.state.nudgeNonce;
      _shake.forward(from: 0);
      _overlayWink = 'nudge';
      _overlayCharacter = widget.state.lastNudgeCharacter;
    }
    if (widget.state.lastWinkChat == widget.pin &&
        widget.state.winkNonce != _seenWink &&
        widget.state.lastWinkId != null) {
      _seenWink = widget.state.winkNonce;
      _overlayWink = widget.state.lastWinkId;
      _overlayCharacter = widget.state.lastWinkCharacter;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final chat = widget.state.vault.chats[widget.pin];
    final messages = widget.state.vault.readMessages(widget.pin);
    final remaining = widget.state.vault.nudges.label(widget.pin);
    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) {
        final t = _shake.value;
        final dx = math.sin(t * math.pi * 14) * 28 * (1 - t);
        final rot = math.sin(t * math.pi * 12) * 0.02 * (1 - t);
        return Transform.rotate(
          angle: rot,
          child: Transform.translate(offset: Offset(dx, 0), child: child),
        );
      },
      child: Stack(
        children: [
          Scaffold(
        appBar: ChatAppBar(
          characterId: widget.state.characterFor(widget.pin),
          label: widget.state.vault.contacts[widget.pin]?.label ?? widget.pin,
          onVoice: () async {
            await widget.state.startCall(widget.pin, video: false);
            if (context.mounted) {
              Navigator.push(context, MaterialPageRoute(builder: (_) => CallScreen(state: widget.state, pin: widget.pin, video: false)));
            }
          },
          onVideo: () async {
            await widget.state.startCall(widget.pin, video: true);
            if (context.mounted) {
              Navigator.push(context, MaterialPageRoute(builder: (_) => CallScreen(state: widget.state, pin: widget.pin, video: true)));
            }
          },
          onMenu: (v) async {
            if (v == 'safety') {
              Navigator.push(context, MaterialPageRoute(builder: (_) => SafetyScreen(state: widget.state, pin: widget.pin)));
            } else if (v == 'delete') {
              final ok = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: Text(l10n.t('wipeChatTitle')),
                  content: Text(l10n.t('wipeChatBody')),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.t('cancel'))),
                    TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.t('confirmWipe'))),
                  ],
                ),
              );
              if (ok == true) {
                await widget.state.deleteChat(widget.pin);
                if (context.mounted) Navigator.pop(context);
              }
            } else {
              await widget.state.setDisappear(widget.pin, int.parse(v));
            }
          },
          menuItems: [
            PopupMenuItem(value: '30', child: Text(l10n.t('disappear30s'))),
            PopupMenuItem(value: '300', child: Text(l10n.t('disappear5m'))),
            PopupMenuItem(value: '3600', child: Text(l10n.t('disappear1h'))),
            PopupMenuItem(value: '21600', child: Text(l10n.t('disappear6h'))),
            PopupMenuItem(value: '86400', child: Text(l10n.t('disappear24h'))),
            PopupMenuItem(value: 'safety', child: Text(l10n.t('safetyNumber'))),
            PopupMenuItem(value: 'delete', child: Text(l10n.t('wipeChat'))),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                l10n.fill('chatMeta', {
                  'timer': _fmt(chat?.disappearSeconds ?? 86400),
                  'quota': remaining,
                }),
                style: Ark8Theme.mono.copyWith(color: Ark8Theme.muted, fontSize: 11),
              ),
            ),
            if (chat?.lateOpenWipeAt != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  formatCountdown(chat!.lateOpenWipeAt! - DateTime.now().millisecondsSinceEpoch),
                  textAlign: TextAlign.center,
                  style: Ark8Theme.mono.copyWith(
                    color: Ark8Theme.phosphor,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
              ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: messages.length,
                itemBuilder: (context, i) {
                  final m = messages[i];
                  final mine = m.outgoing;
                  final accent = m.kind == 'ping' || m.kind == 'nudge' || m.kind == 'wink';
                  final compact = m.kind == 'photo' || m.kind == 'video' || m.kind == 'voice_note';
                  final receipt = mine
                      ? Text(
                          m.status == 'read' ? 'R' : m.status == 'delivered' ? 'D' : '',
                          style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.bold, fontSize: 11),
                        )
                      : null;
                  if (compact) {
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                          children: [
                            if (m.kind == 'voice_note')
                              VoiceNoteBubble(
                                message: m,
                                onListen: () => _listenVoice(m),
                              )
                            else
                              ViewOncePill(
                                message: m,
                                onOpen: m.viewOnceSpent ? null : () => _openViewOnce(m),
                              ),
                            ?receipt,
                          ],
                        ),
                      ),
                    );
                  }
                  return Align(
                    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: accent
                            ? Ark8Theme.phosphor.withValues(alpha: 0.10)
                            : mine
                                ? Ark8Theme.bubbleOut
                                : Ark8Theme.bubbleIn,
                        borderRadius: BorderRadius.circular(2),
                        border: Border.all(color: accent ? Ark8Theme.phosphorDim : Ark8Theme.line, width: 1),
                      ),
                      child: Column(
                        crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                        children: [
                          if (m.kind == 'wink')
                            WinkBubble(winkId: m.body)
                          else if (m.kind == 'sticker')
                            Ark8Sticker(stickerId: m.body)
                          else if (m.kind == 'gif' && m.mediaB64 != null)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: Image.memory(
                                b64ToBytes(m.mediaB64!),
                                width: 168,
                                gaplessPlayback: true,
                              ),
                            )
                          else
                            Text(
                              m.body,
                              style: (m.kind == 'ping' || m.kind == 'nudge' ? Ark8Theme.mono : const TextStyle()).copyWith(
                                color: accent ? Ark8Theme.phosphor : Ark8Theme.text,
                                fontWeight: accent ? FontWeight.w700 : FontWeight.w400,
                              ),
                            ),
                          ?receipt,
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: Column(
                  children: [
                    Wrap(
                      spacing: 2,
                      runSpacing: 0,
                      children: [
                          TextButton(
                            style: _composerActionStyle,
                            onPressed: () async {
                              final emoji = await showEmojiPicker(context);
                              if (emoji == null) return;
                              input.text = '${input.text}$emoji';
                              input.selection = TextSelection.collapsed(offset: input.text.length);
                            },
                            child: Text(l10n.t('emoji'), style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                          TextButton(
                            style: _composerActionStyle,
                            onPressed: () async {
                              final id = await showStickerPicker(context);
                              if (id != null) await widget.state.sendSticker(widget.pin, id);
                            },
                            child: Text(l10n.t('sticker'), style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                          TextButton(
                            style: _composerActionStyle,
                            onPressed: () async {
                              try {
                                final bytes = await pickGifBytes();
                                if (bytes != null) await widget.state.sendGif(widget.pin, bytes);
                              } catch (e) {
                                widget.state.reportError(e.toString());
                              }
                            },
                            child: Text(l10n.t('gif'), style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                          TextButton(
                            style: _composerActionStyle,
                            onPressed: () async {
                              try {
                                if (_recordingVoice) {
                                  final bytes = await mediaIo.stopVoiceRecord();
                                  setState(() => _recordingVoice = false);
                                  if (bytes != null) await widget.state.sendVoiceNote(widget.pin, bytes);
                                } else {
                                  final started = await mediaIo.startVoiceRecord();
                                  if (started) {
                                    setState(() => _recordingVoice = true);
                                  } else {
                                    final bytes = await mediaIo.pickVoiceBytes();
                                    if (bytes != null) await widget.state.sendVoiceNote(widget.pin, bytes);
                                  }
                                }
                              } catch (e) {
                                setState(() => _recordingVoice = false);
                                widget.state.reportError(e.toString());
                              }
                            },
                            child: Text(
                              _recordingVoice ? l10n.t('stopSend') : l10n.t('voiceNote'),
                              style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12),
                            ),
                          ),
                          TextButton(
                            style: _composerActionStyle,
                            onPressed: () async {
                              try {
                                final bytes = await mediaIo.pickPhotoBytes();
                                if (bytes != null) await widget.state.sendPhoto(widget.pin, bytes);
                              } catch (e) {
                                widget.state.reportError(e.toString());
                              }
                            },
                            child: Text(l10n.t('photo'), style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                          TextButton(
                            style: _composerActionStyle,
                            onPressed: () async {
                              try {
                                final bytes = await mediaIo.pickVideoBytes();
                                if (bytes != null) await widget.state.sendVideo(widget.pin, bytes);
                              } catch (e) {
                                widget.state.reportError(e.toString());
                              }
                            },
                            child: Text(l10n.t('video'), style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                          TextButton(
                            style: _composerActionStyle,
                            onPressed: () => widget.state.sendPing(widget.pin),
                            child: Text(l10n.t('ping'), style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800)),
                          ),
                          TextButton(
                            style: _composerActionStyle,
                            onPressed: remaining.startsWith('0/') ? null : () => widget.state.sendNudge(widget.pin),
                            child: Text(l10n.fill('nudge', {'quota': remaining}), style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                          PopupMenuButton<String>(
                            tooltip: l10n.t('wink'),
                            onSelected: (id) => widget.state.sendWink(widget.pin, id),
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'kiss', child: Text(l10n.t('kiss'))),
                              PopupMenuItem(value: 'water_balloon', child: Text(l10n.t('waterBalloon'))),
                              PopupMenuItem(value: 'hug', child: Text(l10n.t('hug'))),
                              PopupMenuItem(value: 'knock', child: Text(l10n.t('knock'))),
                              PopupMenuItem(value: 'high_five', child: Text(l10n.t('highFive'))),
                              PopupMenuItem(value: 'shhh', child: Text(l10n.t('shhh'))),
                              PopupMenuItem(value: 'wink', child: Text(l10n.t('winkEffect'))),
                            ],
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(l10n.t('wink'), style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12)),
                            ),
                          ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: input,
                            decoration: InputDecoration(hintText: l10n.t('messageHint')),
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            final text = input.text.trim();
                            if (text.isEmpty) return;
                            widget.state.sendText(widget.pin, text);
                            input.clear();
                          },
                          icon: const Icon(Icons.send, color: Ark8Theme.phosphor),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
          ),
          if (_overlayWink != null)
            Positioned.fill(
              child: WinkOverlay(
                key: ValueKey('${_overlayWink!}-${widget.state.nudgeNonce}-${widget.state.winkNonce}'),
                winkId: _overlayWink!,
                characterId: _overlayCharacter ?? widget.state.characterFor(widget.pin),
                onDone: () {
                  if (mounted) {
                    setState(() {
                      _overlayWink = null;
                      _overlayCharacter = null;
                    });
                  }
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _listenVoice(ChatMessage message) async {
    if (message.mediaB64 == null) return;
    final bytes = b64ToBytes(message.mediaB64!);
    await mediaIo.playVoiceBytes(bytes);
    if (!message.outgoing) {
      await widget.state.listenVoiceNote(widget.pin, message.id);
    }
    zeroBytes(bytes);
  }

  Future<void> _openViewOnce(ChatMessage message) async {
    if (message.viewOnceSpent) return;
    final bytes = widget.state.consumeViewOnce(widget.pin, message.id);
    if (bytes == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ViewOnceViewer(kind: message.kind, bytes: bytes),
      ),
    );
    zeroBytes(bytes);
  }

  String _fmt(int seconds) {
    if (seconds < 60) return '${seconds}s';
    if (seconds < 3600) return '${seconds ~/ 60}m';
    return '${seconds ~/ 3600}h';
  }
}

class SafetyScreen extends StatelessWidget {
  const SafetyScreen({super.key, required this.state, required this.pin});
  final AppState state;
  final String pin;
  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('safetyNumber'))),
      body: FutureBuilder<String>(
        future: state.safetyFor(pin),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(l10n.t('compareSafety'), style: const TextStyle(color: Ark8Theme.muted)),
                const SizedBox(height: 16),
                Text(snap.data!, textAlign: TextAlign.center, style: Ark8Theme.mono.copyWith(fontSize: 18, height: 1.6, letterSpacing: 1.1)),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () {
                    state.verifyContact(pin);
                    Navigator.pop(context);
                  },
                  child: Text(l10n.t('markVerified')),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('settingsTitle'))),
      body: ListView(
        children: [
          ListTile(
            title: Text(l10n.t('language')),
            subtitle: Text(
              state.languageOverride == 'system'
                  ? l10n.t('languageSystem')
                  : (languageNativeNames[state.languageOverride] ?? state.languageOverride),
            ),
            onTap: () async {
              final chosen = await showModalBottomSheet<String>(
                context: context,
                backgroundColor: Ark8Theme.surface,
                builder: (_) => ListView(
                  children: [
                    ListTile(
                      title: Text(l10n.t('languageSystem')),
                      trailing: state.languageOverride == 'system' ? const Icon(Icons.check, color: Ark8Theme.phosphor) : null,
                      onTap: () => Navigator.pop(context, 'system'),
                    ),
                    for (final code in supportedLanguages)
                      ListTile(
                        title: Text(languageNativeNames[code] ?? code),
                        trailing: state.languageOverride == code ? const Icon(Icons.check, color: Ark8Theme.phosphor) : null,
                        onTap: () => Navigator.pop(context, code),
                      ),
                  ],
                ),
              );
              if (chosen != null) await state.setLanguage(chosen);
            },
          ),
          ListTile(
            title: Text(l10n.t('avatar')),
            subtitle: Text(characterById(state.characterId)?.codename ?? state.characterId),
            leading: Ark8Avatar(characterId: state.characterId, size: 40),
            onTap: () => _pickCharacter(context),
          ),
          SwitchListTile(
            title: Text(l10n.t('biometricLock')),
            value: state.biometricEnabled,
            onChanged: state.setBiometric,
          ),
          ListTile(
            title: Text(l10n.t('setAppPin')),
            onTap: () async {
              final controller = TextEditingController();
              final pin = await showDialog<String>(
                context: context,
                builder: (_) => AlertDialog(
                  title: Text(l10n.t('appPinHint')),
                  content: TextField(controller: controller, obscureText: true, keyboardType: TextInputType.number),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, controller.text), child: Text(l10n.t('save'))),
                  ],
                ),
              );
              if (pin != null && pin.length >= 4) await state.setLockPin(pin);
            },
          ),
          ListTile(
            title: Text(l10n.t('nearbyMode')),
            subtitle: Text(l10n.t('nearbySubtitle')),
            onTap: () async {
              final nearby = NativeNearbyTransport(Theme.of(context).platform == TargetPlatform.iOS ? 'multipeer' : 'ble');
              await nearby.start();
              if (state.identity != null) await nearby.advertise(state.identity!.pin);
            },
          ),
          ListTile(
            title: Text(l10n.t('panicWipe'), style: const TextStyle(color: Ark8Theme.danger)),
            subtitle: Text(l10n.t('panicWipeSubtitle')),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: Text(l10n.t('panicWipeTitle')),
                  content: Text(l10n.t('panicWipeBody')),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.t('cancel'))),
                    TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.t('confirmWipe'))),
                  ],
                ),
              );
              if (ok == true) {
                await state.panicWipe();
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _pickCharacter(BuildContext context) async {
    final l10n = Ark8L10n.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Ark8Theme.surface,
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.t('chooseCharacter'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(l10n.t('characterHint'), style: const TextStyle(color: Ark8Theme.muted, fontSize: 12)),
              const SizedBox(height: 12),
              CharacterPickerGrid(
                selectedId: state.characterId,
                onSelected: (id) async {
                  await state.setCharacter(id);
                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class CallScreen extends StatelessWidget {
  const CallScreen({super.key, required this.state, required this.pin, required this.video});
  final AppState state;
  final String pin;
  final bool video;
  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(video ? l10n.t('videoTitle') : l10n.t('voiceTitle'), style: const TextStyle(fontSize: 24, letterSpacing: 2)),
            const SizedBox(height: 8),
            Text(l10n.t('turnRelay'), style: const TextStyle(color: Ark8Theme.muted)),
            const SizedBox(height: 32),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Ark8Theme.danger),
              onPressed: () async {
                await state.hangup(pin);
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(l10n.t('hangUp')),
            ),
          ],
        ),
      ),
    );
  }
}

class IncomingCallBanner extends StatelessWidget {
  const IncomingCallBanner({super.key, required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) {
    if (state.incomingCallFrom == null) return const SizedBox.shrink();
    final l10n = Ark8L10n.of(context);
    return Material(
      color: Ark8Theme.surfaceAlt,
      child: ListTile(
        title: Text(
          l10n.fill('incomingFrom', {
            'kind': state.incomingVideo ? l10n.t('incomingVideo') : l10n.t('incomingVoice'),
            'pin': state.incomingCallFrom ?? '',
          }),
        ),
        trailing: FilledButton(
          onPressed: () async {
            await state.acceptCall();
            if (context.mounted) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CallScreen(state: state, pin: state.incomingCallFrom ?? '', video: state.incomingVideo),
                ),
              );
            }
          },
          child: Text(l10n.t('accept')),
        ),
      ),
    );
  }
}

// keep clipboard available for PIN copy later
void copyPin(String pin) => Clipboard.setData(ClipboardData(text: pin));
