import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'app_state.dart';
import 'composer_sheets.dart';
import 'crypto/crypto.dart';
import 'models.dart';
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
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Ark8Wordmark(size: 42),
            const SizedBox(height: 8),
            const Text('A zero-trace sanctuary.', style: TextStyle(color: Ark8Theme.muted)),
            const SizedBox(height: 28),
            TextField(
              controller: _pin,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: 'App PIN'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => widget.state.unlock(pin: _pin.text),
              child: const Text('Unlock'),
            ),
            TextButton(
              onPressed: () => widget.state.unlock(),
              child: const Text('Use biometrics'),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Ark8Wordmark(size: 40),
              const SizedBox(height: 8),
              const Text(
                'Anonymous PIN identity. No phone. No email. Messages vanish within 24 hours.',
                style: TextStyle(color: Ark8Theme.muted, height: 1.4),
              ),
              const SizedBox(height: 28),
              TextField(controller: relay, decoration: const InputDecoration(labelText: 'Relay URL')),
              const SizedBox(height: 12),
              TextField(controller: invite, decoration: const InputDecoration(labelText: 'Invite code')),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: const TextStyle(color: Ark8Theme.danger)),
              ],
              const Spacer(),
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
                            );
                          } catch (e) {
                            setState(() => error = e.toString());
                          } finally {
                            if (mounted) setState(() => busy = false);
                          }
                        },
                  child: Text(busy ? 'Forging identity…' : 'Create ARK8 PIN'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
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
                ? const Center(child: Text('No chats. Add a PIN to begin.', style: TextStyle(color: Ark8Theme.muted)))
                : ListView.separated(
                    itemCount: threads.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final chat = threads[i];
                      final contact = state.vault.contacts[chat.pin];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Ark8Theme.surfaceAlt,
                          child: Text(chat.pin.substring(0, 1), style: const TextStyle(color: Ark8Theme.green)),
                        ),
                        title: Text(
                          contact?.label ?? chat.pin,
                          style: contact?.displayName == null ? Ark8Theme.mono : null,
                        ),
                        subtitle: Text(
                          _preview(chat.last),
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

  String _preview(ChatMessage? last) {
    if (last == null) return 'Encrypted chat';
    if (last.kind == 'sticker') return stickerLabel(last.body);
    if (last.kind == 'gif') return 'GIF';
    if (last.kind == 'wink') return winkLabel(last.body);
    return last.body;
  }
}

class PinCard extends StatelessWidget {
  const PinCard({super.key, required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) {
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
                const Text('YOUR ARK8 PIN', style: TextStyle(color: Ark8Theme.muted, letterSpacing: 1.4, fontSize: 11)),
                const SizedBox(height: 6),
                Text(id.pin, style: Ark8Theme.mono.copyWith(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 1.8)),
                const SizedBox(height: 4),
                const Text('Share this PIN or QR. Nothing else.', style: TextStyle(color: Ark8Theme.muted, fontSize: 12)),
              ],
            ),
          ),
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
    return Scaffold(
      appBar: AppBar(title: const Text('ARK8 PIN')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            PinCard(state: state),
            const SizedBox(height: 24),
            const Text('Scan a contact QR or type their 8-character PIN.', style: TextStyle(color: Ark8Theme.muted)),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Add contact')),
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
              child: const Text('Add by PIN'),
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

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.state, required this.pin});
  final AppState state;
  final String pin;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with SingleTickerProviderStateMixin {
  final input = TextEditingController();
  late final AnimationController _shake;
  int _seenNudge = 0;
  int _seenWink = 0;
  String? _overlayWink;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
    widget.state.addListener(_onState);
    widget.state.markChatRead(widget.pin);
    _seenNudge = widget.state.nudgeNonce;
    _seenWink = widget.state.winkNonce;
  }

  @override
  void dispose() {
    widget.state.removeListener(_onState);
    _shake.dispose();
    input.dispose();
    super.dispose();
  }

  void _onState() {
    if (!mounted) return;
    if (widget.state.lastNudgePin == widget.pin && widget.state.nudgeNonce != _seenNudge) {
      _seenNudge = widget.state.nudgeNonce;
      _shake.forward(from: 0);
    }
    if (widget.state.lastWinkChat == widget.pin &&
        widget.state.winkNonce != _seenWink &&
        widget.state.lastWinkId != null) {
      _seenWink = widget.state.winkNonce;
      _overlayWink = widget.state.lastWinkId;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.state.vault.chats[widget.pin];
    final messages = widget.state.vault.readMessages(widget.pin);
    final remaining = widget.state.vault.nudges.label(widget.pin);
    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) {
        final t = _shake.value;
        final dx = math.sin(t * math.pi * 10) * 18 * (1 - t);
        final rot = math.sin(t * math.pi * 8) * 0.012 * (1 - t);
        return Transform.rotate(
          angle: rot,
          child: Transform.translate(offset: Offset(dx, 0), child: child),
        );
      },
      child: Stack(
        children: [
          Scaffold(
        appBar: AppBar(
          title: Text(
            widget.state.vault.contacts[widget.pin]?.label ?? widget.pin,
            style: Ark8Theme.mono.copyWith(fontSize: 16, letterSpacing: 1.2),
          ),
          actions: [
            IconButton(
              tooltip: 'Voice call',
              onPressed: () async {
                await widget.state.startCall(widget.pin, video: false);
                if (context.mounted) {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => CallScreen(state: widget.state, pin: widget.pin, video: false)));
                }
              },
              icon: const Icon(Icons.call),
            ),
            IconButton(
              tooltip: 'Video call',
              onPressed: () async {
                await widget.state.startCall(widget.pin, video: true);
                if (context.mounted) {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => CallScreen(state: widget.state, pin: widget.pin, video: true)));
                }
              },
              icon: const Icon(Icons.videocam),
            ),
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'safety') {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => SafetyScreen(state: widget.state, pin: widget.pin)));
                } else if (v == 'delete') {
                  await widget.state.deleteChat(widget.pin);
                  if (context.mounted) Navigator.pop(context);
                } else {
                  await widget.state.setDisappear(widget.pin, int.parse(v));
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: '30', child: Text('Disappear 30s')),
                PopupMenuItem(value: '300', child: Text('Disappear 5m')),
                PopupMenuItem(value: '3600', child: Text('Disappear 1h')),
                PopupMenuItem(value: '21600', child: Text('Disappear 6h')),
                PopupMenuItem(value: '86400', child: Text('Disappear 24h')),
                PopupMenuItem(value: 'safety', child: Text('Safety number')),
                PopupMenuItem(value: 'delete', child: Text('Wipe chat')),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                'DISAPPEAR ${_fmt(chat?.disappearSeconds ?? 86400)}  ·  24H CEILING  ·  NUDGE $remaining',
                style: Ark8Theme.mono.copyWith(color: Ark8Theme.muted, fontSize: 11),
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
                          if (mine)
                            Text(
                              m.status == 'read' ? 'R' : m.status == 'delivered' ? 'D' : '',
                              style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.bold, fontSize: 11),
                            ),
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
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: () async {
                              final emoji = await showEmojiPicker(context);
                              if (emoji == null) return;
                              input.text = '${input.text}$emoji';
                              input.selection = TextSelection.collapsed(offset: input.text.length);
                            },
                            child: Text('EMOJI', style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                          TextButton(
                            onPressed: () async {
                              final id = await showStickerPicker(context);
                              if (id != null) await widget.state.sendSticker(widget.pin, id);
                            },
                            child: Text('STICKER', style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                          TextButton(
                            onPressed: () async {
                              try {
                                final bytes = await pickGifBytes();
                                if (bytes != null) await widget.state.sendGif(widget.pin, bytes);
                              } catch (e) {
                                widget.state.reportError(e.toString());
                              }
                            },
                            child: Text('GIF', style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                          TextButton(
                            onPressed: () => widget.state.sendPing(widget.pin),
                            child: Text('PING!', style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800)),
                          ),
                          TextButton(
                            onPressed: remaining.startsWith('0/') ? null : () => widget.state.sendNudge(widget.pin),
                            child: Text('NUDGE $remaining', style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Wink',
                            onSelected: (id) => widget.state.sendWink(widget.pin, id),
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'kiss', child: Text('Kiss')),
                              PopupMenuItem(value: 'water_balloon', child: Text('Water Balloon')),
                              PopupMenuItem(value: 'spark', child: Text('Ping/Spark')),
                            ],
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text('WINK', style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontWeight: FontWeight.w800, fontSize: 12)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: input,
                            decoration: const InputDecoration(hintText: 'Message'),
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
                winkId: _overlayWink!,
                onDone: () {
                  if (mounted) setState(() => _overlayWink = null);
                },
              ),
            ),
        ],
      ),
    );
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
    return Scaffold(
      appBar: AppBar(title: const Text('Safety number')),
      body: FutureBuilder<String>(
        future: state.safetyFor(pin),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Text('Compare this number out of band.', style: TextStyle(color: Ark8Theme.muted)),
                const SizedBox(height: 16),
                Text(snap.data!, textAlign: TextAlign.center, style: Ark8Theme.mono.copyWith(fontSize: 18, height: 1.6, letterSpacing: 1.1)),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () {
                    state.verifyContact(pin);
                    Navigator.pop(context);
                  },
                  child: const Text('Mark verified'),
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
    return Scaffold(
      appBar: AppBar(title: const Text('ARK8 settings')),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text('Biometric lock'),
            value: state.biometricEnabled,
            onChanged: state.setBiometric,
          ),
          ListTile(
            title: const Text('Set app PIN lock'),
            onTap: () async {
              final controller = TextEditingController();
              final pin = await showDialog<String>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('App PIN'),
                  content: TextField(controller: controller, obscureText: true, keyboardType: TextInputType.number),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Save')),
                  ],
                ),
              );
              if (pin != null && pin.length >= 4) await state.setLockPin(pin);
            },
          ),
          ListTile(
            title: const Text('Nearby offline mode'),
            subtitle: const Text('BLE / Wi-Fi Direct / Multipeer'),
            onTap: () async {
              final nearby = NativeNearbyTransport(Theme.of(context).platform == TargetPlatform.iOS ? 'multipeer' : 'ble');
              await nearby.start();
              if (state.identity != null) await nearby.advertise(state.identity!.pin);
            },
          ),
          ListTile(
            title: const Text('Panic wipe', style: TextStyle(color: Ark8Theme.danger)),
            subtitle: const Text('Destroy local keys, messages, and PIN'),
            onTap: () async {
              await state.panicWipe();
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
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
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(video ? 'ARK8 video' : 'ARK8 voice', style: const TextStyle(fontSize: 24, letterSpacing: 2)),
            const SizedBox(height: 8),
            const Text('TURN relay · peer IPs hidden', style: TextStyle(color: Ark8Theme.muted)),
            const SizedBox(height: 32),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Ark8Theme.danger),
              onPressed: () async {
                await state.hangup(pin);
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Hang up'),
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
    return Material(
      color: Ark8Theme.surfaceAlt,
      child: ListTile(
        title: Text('Incoming ${state.incomingVideo ? 'video' : 'voice'} from ${state.incomingCallFrom}'),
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
          child: const Text('Accept'),
        ),
      ),
    );
  }
}

// keep clipboard available for PIN copy later
void copyPin(String pin) => Clipboard.setData(ClipboardData(text: pin));
