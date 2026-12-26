import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'app_state.dart';
import 'config.dart';
import 'avatar_view.dart';
import 'chat_theme.dart';
import 'composer_sheets.dart';
import 'media_drawer.dart';
import 'crypto/crypto.dart';
import 'l10n/ark8_l10n.dart';
import 'l10n/locale_resolve.dart';
import 'media_view.dart';
import 'message_status.dart';
import 'msn_emoticon.dart';
import 'profile_crop.dart';
import 'models.dart';
import 'services/media_io.dart';
import 'services/permissions.dart';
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
            const Ark8Emblem(size: 148),
            const SizedBox(height: 8),
            Text(l10n.t('tagline'), style: TextStyle(color: Ark8Theme.muted)),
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
            if (widget.state.lockError != null) ...[
              const SizedBox(height: 12),
              Text(widget.state.lockError!, textAlign: TextAlign.center, style: const TextStyle(color: Ark8Theme.danger)),
            ],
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
  final nickname = TextEditingController();
  bool busy = false;
  String? error;
  late String selectedCharacter;
  late final PageController _carousel;
  late final PageController _briefing;
  bool briefingDone = false;
  int briefingPage = 0;
  String avatarMode = 'robot';
  String? profilePhotoB64;
  final _media = MediaIo();

  @override
  void initState() {
    super.initState();
    selectedCharacter = widget.state.pendingCharacterId;
    nickname.text = widget.state.nickname;
    _briefing = PageController();
    final initial = ark8Characters.indexWhere((c) => c.id == selectedCharacter);
    _carousel = PageController(viewportFraction: 0.42, initialPage: initial < 0 ? 0 : initial);
    unawaited(widget.state.privacy.disableSecureFlag());
  }

  @override
  void dispose() {
    nickname.dispose();
    _carousel.dispose();
    _briefing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    if (!briefingDone) {
      return Ark8FormFrame(
        child: _OnboardingBriefing(
        controller: _briefing,
        page: briefingPage,
        onPage: (i) => setState(() => briefingPage = i),
        onSkip: () => setState(() => briefingDone = true),
        onNext: () {
          if (briefingPage >= 2) {
            setState(() => briefingDone = true);
          } else {
            _briefing.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
          }
        },
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Ark8FormFrame(
          child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            children: [
              const Spacer(),
              const Center(child: Ark8Wordmark(size: 42)),
              const SizedBox(height: 10),
              Text(
                l10n.t('onboardingBlurb'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Ark8Theme.muted, height: 1.4),
              ),
              const SizedBox(height: 20),
              _AvatarModeToggle(
                mode: avatarMode,
                photoB64: profilePhotoB64,
                characterId: selectedCharacter,
                onMode: (mode) async {
                  if (mode == 'photo') {
                    final raw = await _media.pickProfilePhotoBytes();
                    if (raw == null || !mounted) return;
                    if (!context.mounted) return;
                    final photo = await Navigator.push<String>(
                      context,
                      MaterialPageRoute(builder: (_) => ProfileCropScreen(bytes: raw)),
                    );
                    if (photo == null) return;
                    setState(() {
                      avatarMode = 'photo';
                      profilePhotoB64 = photo;
                    });
                  } else {
                    setState(() => avatarMode = 'robot');
                  }
                },
              ),
              const SizedBox(height: 16),
              Text(l10n.t('chooseCharacter'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              SizedBox(
                height: 168,
                child: PageView.builder(
                  controller: _carousel,
                  onPageChanged: (i) {
                    setState(() => selectedCharacter = ark8Characters[i].id);
                    widget.state.pendingCharacterId = ark8Characters[i].id;
                  },
                  itemCount: ark8Characters.length,
                  itemBuilder: (context, i) {
                    final character = ark8Characters[i];
                    final selected = character.id == selectedCharacter;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(
                        children: [
                          Ark8Avatar(
                            characterId: character.id,
                            size: selected ? 108 : 88,
                            glow: selected,
                            circular: false,
                            fullBody: true,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            character.codename,
                            style: TextStyle(
                              color: selected ? Ark8Theme.amber : Ark8Theme.muted,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: nickname,
                textCapitalization: TextCapitalization.words,
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  labelText: l10n.t('nickname'),
                  hintText: l10n.t('nicknameHint'),
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: Ark8Theme.danger)),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          final chosen = nickname.text.trim();
                          if (chosen.isEmpty) {
                            setState(() => error = l10n.t('nicknameRequired'));
                            return;
                          }
                          setState(() {
                            busy = true;
                            error = null;
                          });
                          try {
                            await widget.state.completeOnboarding(
                              relayUrl: kDefaultRelayUrl,
                              inviteCode: '',
                              characterId: selectedCharacter,
                              nickname: chosen,
                              avatarMode: avatarMode,
                              profilePhotoB64: profilePhotoB64,
                            );
                          } catch (e) {
                            if (mounted) setState(() => error = widget.state.friendlyRelayMessage(e));
                          } finally {
                            if (mounted) setState(() => busy = false);
                          }
                        },
                  child: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                        )
                      : Text(l10n.t('continue')),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _OnboardingBriefing extends StatelessWidget {
  const _OnboardingBriefing({
    required this.controller,
    required this.page,
    required this.onPage,
    required this.onSkip,
    required this.onNext,
  });

  final PageController controller;
  final int page;
  final ValueChanged<int> onPage;
  final VoidCallback onSkip;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final cards = [
      (Icons.shield_outlined, l10n.t('introSecurityTitle'), l10n.t('introSecurityBody')),
      (Icons.qr_code_2, l10n.t('introPinTitle'), l10n.t('introPinBody')),
      (Icons.auto_delete_outlined, l10n.t('introWipeTitle'), l10n.t('introWipeBody')),
    ];
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: onSkip, child: Text(l10n.t('skip'))),
              ),
              const Ark8Wordmark(size: 28),
              const SizedBox(height: 18),
              Expanded(
                child: PageView.builder(
                  controller: controller,
                  onPageChanged: onPage,
                  itemCount: cards.length,
                  itemBuilder: (context, i) {
                    final card = cards[i];
                    return Container(
                      margin: const EdgeInsets.symmetric(vertical: 8),
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Ark8Theme.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Ark8Theme.line),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(card.$1, size: 42, color: Ark8Theme.amber),
                          const SizedBox(height: 18),
                          Text(card.$2, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 14),
                          Text(card.$3, textAlign: TextAlign.center, style: const TextStyle(color: Ark8Theme.muted, height: 1.45)),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 3; i++)
                    Container(
                      width: i == page ? 18 : 8,
                      height: 8,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: i == page ? Ark8Theme.amber : Ark8Theme.line,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: onNext,
                  child: Text(page >= 2 ? l10n.t('introContinue') : l10n.t('next')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AvatarModeToggle extends StatelessWidget {
  const _AvatarModeToggle({
    required this.mode,
    required this.photoB64,
    required this.characterId,
    required this.onMode,
  });

  final String mode;
  final String? photoB64;
  final String characterId;
  final ValueChanged<String> onMode;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Column(
      children: [
        Ark8ProfileAvatar(
          characterId: characterId,
          photoB64: mode == 'photo' ? photoB64 : null,
          size: 72,
          glow: true,
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'robot', label: Text(l10n.t('avatarRobot')), icon: const Icon(Icons.smart_toy_outlined, size: 16)),
            ButtonSegment(value: 'photo', label: Text(l10n.t('avatarPhoto')), icon: const Icon(Icons.photo_outlined, size: 16)),
          ],
          selected: {mode},
          onSelectionChanged: (v) => onMode(v.first),
        ),
      ],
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
      childAspectRatio: 0.58,
      children: [
        for (final character in ark8Characters)
          InkWell(
            onTap: () => onSelected(character.id),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Ark8Theme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selectedId == character.id ? Ark8Theme.amber : Ark8Theme.line,
                  width: 1,
                ),
              ),
              child: Column(
                children: [
                  Expanded(
                    child: Ark8Avatar(
                      characterId: character.id,
                      size: 52,
                      glow: selectedId == character.id,
                      circular: false,
                      fullBody: true,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    character.codename,
                    style: TextStyle(fontSize: 10, color: Ark8Theme.amber, fontWeight: FontWeight.w700),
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
  Widget build(BuildContext context) => MainShell(state: state);
}

class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.state});
  final AppState state;
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tab = 0;
  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    state.addListener(_onState);
    unawaited(state.privacy.disableSecureFlag());
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    state.removeListener(_onState);
    super.dispose();
  }

  String? _selectedPin;

  void _openChat(String pin) {
    if (isWideLayout(context)) {
      setState(() => _selectedPin = pin);
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(state: state, pin: pin)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final wide = isWideLayout(context);
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            SizedBox(
              width: kSidebarWidth,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  border: Border(right: BorderSide(color: kSidebarDivider)),
                ),
                child: Column(
                  children: [
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
                        child: Row(
                          children: [
                            const Expanded(child: Ark8Wordmark()),
                            IconButton(
                              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QrHubScreen(state: state))),
                              icon: const Icon(Icons.qr_code_2),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      child: SegmentedButton<int>(
                        segments: [
                          ButtonSegment(value: 0, label: Text(l10n.t('tabChats'))),
                          ButtonSegment(value: 1, label: Text(l10n.t('tabContacts'))),
                          ButtonSegment(value: 2, label: Text(l10n.t('tabSettings'))),
                        ],
                        selected: {_tab},
                        onSelectionChanged: (value) => setState(() => _tab = value.first),
                      ),
                    ),
                    Expanded(
                      child: _tab == 2
                          ? const SizedBox.shrink()
                          : _tab == 1
                              ? ContactsTab(state: state, compact: true, onOpenChat: _openChat)
                              : ChatsTab(state: state, compact: true, onOpenChat: _openChat),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _tab == 2
                  ? SettingsScreen(state: state, embedded: true)
                  : _selectedPin == null
                      ? _WideEmptyChat(state: state)
                      : ChatScreen(
                          key: ValueKey(_selectedPin),
                          state: state,
                          pin: _selectedPin!,
                          embedded: true,
                          onClose: () => setState(() => _selectedPin = null),
                        ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          ChatsTab(state: state, onOpenChat: _openChat),
          ContactsTab(state: state, onOpenChat: _openChat),
          SettingsScreen(state: state, embedded: true),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        backgroundColor: Ark8Theme.surface,
        indicatorColor: Ark8Theme.amber.withValues(alpha: 0.18),
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: Badge(
              isLabelVisible: state.incomingRequests.isNotEmpty,
              label: Text('${state.incomingRequests.length}'),
              child: const Icon(Icons.chat_bubble_outline),
            ),
            selectedIcon: Badge(
              isLabelVisible: state.incomingRequests.isNotEmpty,
              label: Text('${state.incomingRequests.length}'),
              child: Icon(Icons.chat_bubble, color: Ark8Theme.amber),
            ),
            label: l10n.t('tabChats'),
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: state.incomingRequests.isNotEmpty,
              label: Text('${state.incomingRequests.length}'),
              child: const Icon(Icons.people_outline),
            ),
            selectedIcon: Badge(
              isLabelVisible: state.incomingRequests.isNotEmpty,
              label: Text('${state.incomingRequests.length}'),
              child: Icon(Icons.people, color: Ark8Theme.amber),
            ),
            label: l10n.t('tabContacts'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings, color: Ark8Theme.amber),
            label: l10n.t('tabSettings'),
          ),
        ],
      ),
    );
  }
}

class _WideEmptyChat extends StatelessWidget {
  const _WideEmptyChat({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return ColoredBox(
      color: Ark8Theme.canvas,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Ark8Emblem(size: 168),
              const SizedBox(height: 16),
              const Ark8Wordmark(size: 28),
              const SizedBox(height: 12),
              Text(
                l10n.t('selectChatHint'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Ark8Theme.muted, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatsTab extends StatefulWidget {
  const ChatsTab({super.key, required this.state, this.onOpenChat, this.compact = false});
  final AppState state;
  final ValueChanged<String>? onOpenChat;
  final bool compact;
  @override
  State<ChatsTab> createState() => _ChatsTabState();
}

class _ChatsTabState extends State<ChatsTab> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onState);
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.state.removeListener(_onState);
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final state = widget.state;
    final onOpenChat = widget.onOpenChat;
    final compact = widget.compact;
    final query = _search.text.trim().toLowerCase();
    final threads = state.threads.where((chat) {
      if (query.isEmpty) return true;
      final label = state.contactLabel(chat.pin).toLowerCase();
      return label.contains(query) || chat.pin.toLowerCase().contains(query);
    }).toList();
    return Scaffold(
      backgroundColor: Ark8Theme.canvas,
      appBar: compact
          ? null
          : AppBar(
              title: const Ark8Wordmark(),
              actions: [
                IconButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QrHubScreen(state: state))),
                  icon: const Icon(Icons.qr_code_2),
                ),
              ],
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: l10n.t('searchChats'),
                prefixIcon: const Icon(Icons.search, color: Ark8Theme.muted),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.close, color: Ark8Theme.muted),
                      ),
              ),
            ),
          ),
          if (state.relayConnecting || state.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Ark8Theme.surfaceAlt,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Ark8Theme.line),
                  ),
                  child: Text(
                    state.relayConnecting ? l10n.t('connectingRelay') : state.error!,
                    style: const TextStyle(color: Ark8Theme.muted, fontSize: 12),
                  ),
                ),
              ),
            ),
          if (state.incomingRequests.isNotEmpty)
            _IncomingRequestList(state: state, onOpenChat: onOpenChat),
          Expanded(
            child: threads.isEmpty && state.incomingRequests.isEmpty
                ? _EmptyState(
                    icon: Icons.forum_outlined,
                    text: l10n.t('noChats'),
                    action: l10n.t('addByQrPin'),
                    onAction: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => QrHubScreen(state: state, initialTab: 1)),
                    ),
                  )
                : ListView.separated(
                    itemCount: threads.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final chat = threads[i];
                      final contact = state.vault.contacts[chat.pin];
                      final unread = chat.messages.where((m) => m.unread).length;
                      return ListTile(
                        leading: Stack(
                          children: [
                            Ark8ProfileAvatar(characterId: state.characterFor(chat.pin), photoB64: state.photoFor(chat.pin), size: 44),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: _StatusDot(status: contact?.status),
                            ),
                          ],
                        ),
                        title: Text(
                          contact?.label ?? chat.pin,
                          style: contact?.displayName == null ? Ark8Theme.mono : null,
                        ),
                        subtitle: Text(
                          contact?.pendingOutgoing == true
                              ? l10n.t('requestSent')
                              : contact?.pendingIncoming == true
                                  ? l10n.t('contactRequest')
                                  : _chatPreview(l10n, chat.last),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Ark8Theme.muted),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              _chatTime(chat.last?.sentAt),
                              style: const TextStyle(color: Ark8Theme.timestamp, fontSize: 11),
                            ),
                            const SizedBox(height: 4),
                            if (unread > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Ark8Theme.amber,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '$unread',
                                  style: const TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.w800),
                                ),
                              )
                            else if (chat.last?.outgoing == true)
                              MessageStatusLabel(
                                status: chat.last!.status,
                                readReceipts: state.readReceipts,
                                messageId: chat.last!.id,
                              ),
                          ],
                        ),
                        onTap: () {
                          if (onOpenChat != null) {
                            onOpenChat(chat.pin);
                          } else {
                            Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(state: state, pin: chat.pin)));
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class ContactsTab extends StatelessWidget {
  const ContactsTab({super.key, required this.state, this.onOpenChat, this.compact = false});
  final AppState state;
  final ValueChanged<String>? onOpenChat;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final contacts = state.vault.contacts.values.toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return Scaffold(
      backgroundColor: Ark8Theme.canvas,
      appBar: compact
          ? null
          : AppBar(
              title: Text(l10n.t('tabContacts')),
              actions: [
                IconButton(
                  key: const ValueKey('invite-friend-contacts'),
                  tooltip: l10n.t('inviteFriend'),
                  onPressed: () => showInviteFriendSheet(context, state),
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                ),
                IconButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QrHubScreen(state: state))),
                  icon: const Icon(Icons.qr_code_2),
                ),
              ],
            ),
      body: contacts.isEmpty
          ? Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: FilledButton.icon(
                    key: const ValueKey('invite-friend-empty'),
                    onPressed: () => showInviteFriendSheet(context, state),
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                    label: Text(l10n.t('inviteFriend')),
                  ),
                ),
                Expanded(
                  child: _EmptyState(
                    icon: Icons.person_outline,
                    text: l10n.t('noContacts'),
                    action: l10n.t('addByQrPin'),
                    onAction: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => QrHubScreen(state: state, initialTab: 1)),
                    ),
                  ),
                ),
              ],
            )
          : Column(
              children: [
                ListTile(
                  key: const ValueKey('invite-friend-list'),
                  leading: Icon(Icons.person_add_alt_1_outlined, color: Ark8Theme.amber),
                  title: Text(l10n.t('inviteFriend')),
                  onTap: () => showInviteFriendSheet(context, state),
                ),
                if (state.incomingRequests.isNotEmpty)
                  _IncomingRequestList(state: state, onOpenChat: onOpenChat),
                Expanded(
                  child: ListView.separated(
              itemCount: contacts.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final contact = contacts[i];
                return ListTile(
                  leading: Stack(
                    children: [
                      Ark8ProfileAvatar(characterId: state.characterFor(contact.pin), photoB64: state.photoFor(contact.pin), size: 44),
                      if (state.shareOnlineStatus)
                        Positioned(right: 0, bottom: 0, child: _StatusDot(status: contact.status)),
                    ],
                  ),
                  title: Text(contact.label),
                  subtitle: Text(
                    contact.pendingOutgoing
                        ? l10n.t('requestSent')
                        : contact.pendingIncoming
                            ? l10n.t('contactRequest')
                            : (contact.statusText != null && contact.statusText!.trim().isNotEmpty)
                                ? contact.statusText!
                                : l10n.t('status_${contact.status ?? 'available'}'),
                    style: const TextStyle(color: Ark8Theme.muted),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(Icons.call_outlined, color: Ark8Theme.text),
                        onPressed: () async {
                          if (!await PermissionsService().ensureCall(context, video: false)) return;
                          await state.startCall(contact.pin, video: false);
                          if (context.mounted) {
                            Navigator.push(context, MaterialPageRoute(builder: (_) => CallScreen(state: state, pin: contact.pin, video: false)));
                          }
                        },
                      ),
                      IconButton(
                        icon: Icon(Icons.videocam_outlined, color: Ark8Theme.text),
                        onPressed: () async {
                          if (!await PermissionsService().ensureCall(context, video: true)) return;
                          await state.startCall(contact.pin, video: true);
                          if (context.mounted) {
                            Navigator.push(context, MaterialPageRoute(builder: (_) => CallScreen(state: state, pin: contact.pin, video: true)));
                          }
                        },
                      ),
                    ],
                  ),
                  onTap: () {
                    if (onOpenChat != null) {
                      onOpenChat!(contact.pin);
                    } else {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(state: state, pin: contact.pin)));
                    }
                  },
                );
              },
                  ),
                ),
              ],
            ),
    );
  }
}

class _IncomingRequestList extends StatelessWidget {
  const _IncomingRequestList({required this.state, this.onOpenChat});
  final AppState state;
  final ValueChanged<String>? onOpenChat;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Column(
      children: [
        for (final contact in state.incomingRequests)
          Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Ark8Theme.surfaceAlt,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Ark8Theme.amber.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.t('contactRequest'), style: TextStyle(color: Ark8Theme.amber, fontWeight: FontWeight.w700, fontSize: 12)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Ark8ProfileAvatar(characterId: state.characterFor(contact.pin), photoB64: state.photoFor(contact.pin), size: 44),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(contact.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => state.declineContact(contact.pin),
                        child: Text(l10n.t('declineContact')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          final name = await showAcceptContactSheet(context, contact);
                          if (name == null) return;
                          await state.acceptContact(contact.pin, name);
                          if (!context.mounted) return;
                          if (onOpenChat != null) {
                            onOpenChat!(contact.pin);
                          } else {
                            Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(state: state, pin: contact.pin)));
                          }
                        },
                        child: Text(l10n.t('acceptContact')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.text, required this.action, required this.onAction});
  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: Ark8Theme.muted),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Ark8Theme.muted)),
            const SizedBox(height: 18),
            FilledButton(onPressed: onAction, child: Text(action)),
          ],
        ),
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({this.status});
  final String? status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'busy' => Ark8Theme.amber,
      'dnd' => Ark8Theme.danger,
      'invisible' => Ark8Theme.muted,
      _ => Ark8Theme.emerald,
    };
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Ark8Theme.canvas, width: 1.5),
      ),
    );
  }
}

String _chatPreview(Ark8L10n l10n, ChatMessage? last) {
  if (last == null) return l10n.t('encryptedChat');
  if (last.kind == 'sticker') return stickerLabel(last.body);
  if (last.kind == 'gif') return l10n.t('gif');
  if (last.kind == 'voice_note') return l10n.t('voiceNote');
  if (last.kind == 'photo') return last.viewOnceSpent ? l10n.t('viewOnceOpened') : l10n.t('photo');
  if (last.kind == 'video') return last.viewOnceSpent ? l10n.t('viewOnceOpened') : l10n.t('video');
  if (last.kind == 'wink') return l10n.winkName(last.body);
  return last.body;
}

String _chatTime(int? sentAt) {
  if (sentAt == null) return '';
  final dt = DateTime.fromMillisecondsSinceEpoch(sentAt);
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

class IdentityScreen extends StatelessWidget {
  const IdentityScreen({super.key, required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) => QrHubScreen(state: state);
}

class QrHubScreen extends StatefulWidget {
  const QrHubScreen({super.key, required this.state, this.initialTab = 0});
  final AppState state;
  final int initialTab;
  @override
  State<QrHubScreen> createState() => _QrHubScreenState();
}

class _QrHubScreenState extends State<QrHubScreen> {
  late int _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 1);
    unawaited(widget.state.privacy.disableSecureFlag());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('qrHub'))),
      body: Ark8FormFrame(
        child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 0, label: Text(l10n.t('myCode')), icon: const Icon(Icons.qr_code_2)),
                ButtonSegment(value: 1, label: Text(l10n.t('addContact')), icon: const Icon(Icons.person_add_alt_1)),
              ],
              selected: {_tab},
              onSelectionChanged: (value) => setState(() => _tab = value.first),
            ),
          ),
          Expanded(
            child: _tab == 0
                ? _MyCodePane(state: widget.state)
                : AddContactScreen(state: widget.state, embedded: true),
          ),
        ],
        ),
      ),
    );
  }
}

class _MyCodePane extends StatefulWidget {
  const _MyCodePane({required this.state});
  final AppState state;

  @override
  State<_MyCodePane> createState() => _MyCodePaneState();
}

class _MyCodePaneState extends State<_MyCodePane> {
  Timer? _tick;
  bool _rotating = false;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onState);
    unawaited(_refreshAlias());
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final left = widget.state.rotatingPinExpiresAt - DateTime.now().millisecondsSinceEpoch;
      if (widget.state.rotatingPin != null && left <= 0) {
        unawaited(_refreshAlias());
      } else {
        setState(() {});
      }
    });
  }

  void _onState() {
    if (!mounted) return;
    if (widget.state.relay?.connected == true && widget.state.rotatingPin == null) {
      unawaited(_refreshAlias());
    }
  }

  @override
  void dispose() {
    widget.state.removeListener(_onState);
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _refreshAlias() async {
    if (_rotating || widget.state.relay?.connected != true) return;
    _rotating = true;
    try {
      await widget.state.rotateContactPin();
    } catch (_) {
      // Keep showing the last shareable PIN if the relay is waking up.
    } finally {
      _rotating = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final id = widget.state.identity!;
    final sharePin = widget.state.rotatingPin ?? id.pin;
    final remainingMs = widget.state.rotatingPinExpiresAt - DateTime.now().millisecondsSinceEpoch;
    final remaining = remainingMs <= 0 ? 0 : ((remainingMs + 999) ~/ 1000).clamp(0, 60);
    final progress = remaining / 60;
    final countdownLabel = '${remaining}s';
    final qrData = encodeQrPayload(
      sharePin,
      bytesToB64(id.sign.publicKey),
      bytesToB64(id.dh.publicKey),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        Center(child: Ark8Avatar(characterId: widget.state.characterId, size: 72)),
        const SizedBox(height: 12),
        Text(
          widget.state.nickname.isEmpty ? l10n.t('ark8Pin') : widget.state.nickname,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 20),
        Center(
          child: SizedBox(
            width: 252,
            height: 252,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 252,
                  height: 252,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 5,
                    color: Ark8Theme.amber,
                    backgroundColor: Ark8Theme.line,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: QrImageView(
                    data: qrData,
                    size: 196,
                    backgroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          countdownLabel,
          textAlign: TextAlign.center,
          style: Ark8Theme.mono.copyWith(color: Ark8Theme.amber, fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.fill('pinRotatesIn', {'seconds': '$remaining'}),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Ark8Theme.muted, fontSize: 12),
        ),
        const SizedBox(height: 12),
        Text(l10n.t('yourPin'), textAlign: TextAlign.center, style: const TextStyle(color: Ark8Theme.muted, letterSpacing: 1.4, fontSize: 11)),
        const SizedBox(height: 8),
        Text(
          sharePin,
          textAlign: TextAlign.center,
          style: Ark8Theme.mono.copyWith(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 1.8),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () {
            copyPin(sharePin);
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.t('pinCopied'))));
          },
          icon: const Icon(Icons.copy_rounded),
          label: Text(l10n.t('copyPin')),
        ),
      ],
    );
  }
}

class AddContactScreen extends StatefulWidget {
  const AddContactScreen({super.key, required this.state, this.embedded = false});
  final AppState state;
  final bool embedded;
  @override
  State<AddContactScreen> createState() => _AddContactScreenState();
}

class _AddContactScreenState extends State<AddContactScreen> {
  final pin = TextEditingController();
  final _scanner = MobileScannerController();
  bool _scanning = false;
  bool _busy = false;
  bool _closed = false;
  String? error;
  String? success;

  @override
  void initState() {
    super.initState();
    unawaited(widget.state.privacy.disableSecureFlag());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_desktopPairing) unawaited(PermissionsService().ensureCamera(context));
    });
  }

  @override
  void dispose() {
    _closed = true;
    pin.dispose();
    unawaited(_scanner.dispose());
    super.dispose();
  }

  Future<void> _pauseScanner() async {
    try {
      await _scanner.stop();
    } catch (_) {}
  }

  Future<void> _resumeScanner() async {
    if (_closed || _desktopPairing) return;
    try {
      await _scanner.start();
    } catch (_) {}
  }

  void _showError(Object e) {
    if (!mounted || _closed) return;
    final message = widget.state.friendlyRelayMessage(e);
    setState(() {
      error = message;
      success = null;
      _scanning = false;
      _busy = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Ark8Theme.danger),
    );
  }

  bool get _desktopPairing => !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  Future<void> _confirmAndOpen(PendingContact pending) async {
    if (!mounted || _closed) return;
    setState(() {
      _scanning = false;
      _busy = false;
    });
    final name = await showSaveContactSheet(context, pending);
    if (name == null) {
      await _resumeScanner();
      return;
    }
    if (!mounted || _closed) return;
    setState(() => _busy = true);
    try {
      await widget.state.sendContactRequest(pending, name);
      if (!mounted || _closed) return;
      final nav = Navigator.of(context);
      final state = widget.state;
      final pin = pending.pin;
      if (nav.canPop()) nav.pop();
      if (!mounted) return;
      await nav.push(MaterialPageRoute(builder: (_) => ChatScreen(state: state, pin: pin)));
    } catch (e) {
      _showError(e);
      await _resumeScanner();
    } finally {
      if (mounted && !_closed) setState(() => _busy = false);
    }
  }

  Future<void> _addByPin() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      error = null;
      success = null;
    });
    try {
      final pending = await widget.state.lookupContact(pin.text);
      await _confirmAndOpen(pending);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted && !_closed) setState(() => _busy = false);
    }
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_scanning || _busy || _closed) return;
    final raw = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
    if (raw == null || raw.isEmpty) return;
    setState(() {
      _scanning = true;
      _busy = true;
      error = null;
      success = null;
    });
    await _pauseScanner();
    try {
      final pending = await widget.state.lookupContact(raw);
      if (!mounted || _closed) return;
      setState(() {
        _scanning = false;
        _busy = false;
      });
      await _confirmAndOpen(pending);
    } catch (e) {
      _showError(e);
      await _resumeScanner();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final body = SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null)
              _StatusBanner(message: error!, color: Ark8Theme.danger)
            else if (success != null)
              _StatusBanner(message: success!, color: Ark8Theme.amber),
            if (error != null || success != null) const SizedBox(height: 16),
            TextField(
              controller: pin,
              textCapitalization: TextCapitalization.characters,
              style: Ark8Theme.mono,
              decoration: InputDecoration(
                hintText: '7K4M-9X2P',
                labelText: _desktopPairing ? l10n.t('desktopPinHint') : null,
              ),
            ),
            if (_desktopPairing) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () async {
                        final data = await Clipboard.getData(Clipboard.kTextPlain);
                        final text = data?.text?.trim() ?? '';
                        if (text.isEmpty) return;
                        pin.text = text;
                        await _addByPin();
                      },
                icon: const Icon(Icons.content_paste),
                label: Text(l10n.t('pastePin')),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _addByPin,
              child: _busy && !_scanning
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                    )
                  : Text(l10n.t('addByPin')),
            ),
            const SizedBox(height: 24),
            if (_desktopPairing)
              Text(
                l10n.t('scannerUnavailable'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Ark8Theme.muted, height: 1.4),
              )
            else
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          MobileScanner(controller: _scanner, onDetect: _onDetect),
                          const IgnorePointer(child: _AmberViewfinder()),
                          if (_scanning)
                            ColoredBox(
                              color: Color(0x66000000),
                              child: Center(
                                child: CircularProgressIndicator(color: Ark8Theme.amber),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('addContact'))),
      body: body,
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.message, required this.color});
  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Text(message, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
    );
  }
}

class _AmberViewfinder extends StatelessWidget {
  const _AmberViewfinder();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _AmberViewfinderPainter());
  }
}

class _AmberViewfinderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFE2A23B)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const inset = 18.0;
    const arm = 28.0;
    final corners = <List<Offset>>[
      [const Offset(inset, inset + arm), const Offset(inset, inset), const Offset(inset + arm, inset)],
      [Offset(size.width - inset - arm, inset), Offset(size.width - inset, inset), Offset(size.width - inset, inset + arm)],
      [Offset(inset, size.height - inset - arm), Offset(inset, size.height - inset), Offset(inset + arm, size.height - inset)],
      [
        Offset(size.width - inset - arm, size.height - inset),
        Offset(size.width - inset, size.height - inset),
        Offset(size.width - inset, size.height - inset - arm),
      ],
    ];
    for (final points in corners) {
      final path = Path()
        ..moveTo(points[0].dx, points[0].dy)
        ..lineTo(points[1].dx, points[1].dy)
        ..lineTo(points[2].dx, points[2].dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Chat header: contact character + saved name stay screen-centered.
/// Encrypted voice/video call actions sit on the trailing edge. No last-seen.
class ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ChatAppBar({
    super.key,
    required this.characterId,
    this.photoB64,
    required this.label,
    required this.onVoice,
    required this.onVideo,
    required this.onMenu,
    required this.menuItems,
    this.onIdentityTap,
    this.showBack = true,
  });

  final bool showBack;
  final String characterId;
  final String? photoB64;
  final String label;
  final VoidCallback onVoice;
  final VoidCallback onVideo;
  final ValueChanged<String> onMenu;
  final List<PopupMenuEntry<String>> menuItems;
  final VoidCallback? onIdentityTap;

  @override
  Size get preferredSize => const Size.fromHeight(118);

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return AppBar(
      centerTitle: true,
      toolbarHeight: 118,
      titleSpacing: 0,
      leading: showBack
          ? IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_back_ios_new, size: 18),
            )
          : null,
      automaticallyImplyLeading: showBack,
      title: const SizedBox.shrink(),
      flexibleSpace: SafeArea(
        child: Center(
          child: GestureDetector(
            onTap: onIdentityTap,
            child: Column(
            key: const ValueKey('chat-header-identity'),
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'ARK8',
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: 11,
                  letterSpacing: 2.2,
                  color: Ark8Theme.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Ark8ProfileAvatar(characterId: characterId, photoB64: photoB64, size: 64),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Ark8Theme.text),
                ),
              ),
            ],
          ),
          ),
        ),
      ),
      actions: [
        IconButton(
          key: const ValueKey('chat-header-voice'),
          tooltip: l10n.t('voiceCall'),
          onPressed: onVoice,
          icon: Icon(Icons.call_outlined, color: Ark8Theme.text),
        ),
        IconButton(
          key: const ValueKey('chat-header-video'),
          tooltip: l10n.t('videoCall'),
          onPressed: onVideo,
          icon: Icon(Icons.videocam_outlined, color: Ark8Theme.text),
        ),
        PopupMenuButton<String>(
          onSelected: onMenu,
          itemBuilder: (_) => menuItems,
        ),
      ],
    );
  }
}

Future<String?> showSaveContactSheet(BuildContext context, PendingContact pending) {
  final l10n = Ark8L10n.of(context);
  final name = TextEditingController(text: pending.suggestedName ?? '');
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Ark8Theme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return Padding(
        padding: EdgeInsets.fromLTRB(24, 20, 24, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Ark8ProfileAvatar(
              characterId: pending.characterId ?? 'ark8_char_1',
              photoB64: pending.photoB64,
              size: 72,
              glow: true,
            ),
            const SizedBox(height: 12),
            Text(l10n.t('sendRequestTitle'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(pending.pin, style: Ark8Theme.mono.copyWith(color: Ark8Theme.muted)),
            const SizedBox(height: 16),
            TextField(
              controller: name,
              autofocus: true,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: l10n.t('nickname'),
                hintText: l10n.t('contactNameHint'),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx, name.text.trim()),
                child: Text(l10n.t('sendRequest')),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  ).whenComplete(name.dispose);
}

Future<String?> showAcceptContactSheet(BuildContext context, Contact contact) {
  final l10n = Ark8L10n.of(context);
  final name = TextEditingController(text: contact.displayName ?? '');
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Ark8Theme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return Padding(
        padding: EdgeInsets.fromLTRB(24, 20, 24, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.t('acceptContact'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(contact.label, style: const TextStyle(color: Ark8Theme.muted)),
            const SizedBox(height: 16),
            TextField(
              controller: name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.t('nickname'),
                hintText: l10n.t('contactNameHint'),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx, name.text.trim()),
                child: Text(l10n.t('acceptContact')),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  ).whenComplete(name.dispose);
}

class _PendingLinkBanner extends StatelessWidget {
  const _PendingLinkBanner({required this.state, required this.pin});
  final AppState state;
  final String pin;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final contact = state.vault.contacts[pin];
    if (contact?.pendingIncoming == true) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.t('contactRequest'), style: TextStyle(color: Ark8Theme.amber, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => state.declineContact(pin),
                    child: Text(l10n.t('declineContact')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      final name = await showAcceptContactSheet(context, contact!);
                      if (name == null) return;
                      await state.acceptContact(pin, name);
                    },
                    child: Text(l10n.t('acceptContact')),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
      child: Text(
        l10n.t('waitingApproval'),
        textAlign: TextAlign.center,
        style: const TextStyle(color: Ark8Theme.muted, height: 1.4),
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.state, required this.pin, this.embedded = false, this.onClose});
  final AppState state;
  final String pin;
  final bool embedded;
  final VoidCallback? onClose;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with SingleTickerProviderStateMixin {
  final input = TextEditingController();
  final mediaIo = MediaIo();
  bool _recordingVoice = false;
  bool _drawerOpen = false;
  int? _recordStartedAt;
  late final AnimationController _shake;
  Timer? _countdown;
  int _seenNudge = 0;
  int _seenWink = 0;
  String? _overlayWink;
  String? _overlayCharacter;
  bool _closed = false;
  late final VoidCallback _inputListener;

  @override
  void initState() {
    super.initState();
    if (widget.state.chatScreenshotProtection) {
      unawaited(widget.state.privacy.enableSecureFlag());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_closed && mounted) unawaited(widget.state.privacy.enableSecureFlag());
      });
    } else {
      unawaited(widget.state.privacy.disableSecureFlag());
    }
    _inputListener = () {
      if (_closed || !mounted) return;
      setState(() {});
      unawaited(widget.state.sendTyping(widget.pin, typing: input.text.trim().isNotEmpty));
    };
    input.addListener(_inputListener);
    _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 2000));
    widget.state.addListener(_onState);
    widget.state.activeChatPin = widget.pin;
    widget.state.markChatRead(widget.pin);
    _seenNudge = widget.state.nudgeNonce;
    _seenWink = widget.state.winkNonce;
    _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_closed || !mounted) return;
      final chat = widget.state.vault.chats[widget.pin];
      final mediaTick = chat?.messages.any((m) => m.consumedAt != null) ?? false;
      if (chat?.lateOpenWipeAt != null || mediaTick) {
        widget.state.vault.purge();
        setState(() {});
      }
    });
  }

  void _releaseChatShield() {
    unawaited(widget.state.privacy.setChatProtected(false));
  }

  void _leaveChat() {
    _releaseChatShield();
    if (widget.embedded) {
      widget.onClose?.call();
      return;
    }
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
  }

  @override
  void dispose() {
    _closed = true;
    _releaseChatShield();
    widget.state.removeListener(_onState);
    input.removeListener(_inputListener);
    if (widget.state.activeChatPin == widget.pin) widget.state.activeChatPin = null;
    _countdown?.cancel();
    _countdown = null;
    _shake.dispose();
    input.dispose();
    super.dispose();
  }

  void _onState() {
    if (_closed || !mounted) return;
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
    final contact = widget.state.vault.contacts[widget.pin];
    final accepted = contact?.accepted ?? false;
    final messages = widget.state.vault.readMessages(widget.pin);
    final remaining = widget.state.vault.nudges.label(widget.pin);
    final look = widget.state.chatLookFor(widget.pin);
    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) {
        final t = _shake.value;
        final shake = _overlayWink == 'nudge' || _shake.isAnimating ? nudgeShakeOffset(t) : Offset.zero;
        final rot = (_overlayWink == 'nudge' || _shake.isAnimating) ? math.sin(t * math.pi * 18) * 0.022 * nudgePulseStrength(t) * nudgeReach(t) : 0.0;
        return Transform.rotate(
          angle: rot,
          child: Transform.translate(offset: shake, child: child),
        );
      },
      child: PopScope(
        canPop: !widget.embedded,
        onPopInvokedWithResult: (didPop, _) {
          _releaseChatShield();
        },
        child: Stack(
        children: [
          Scaffold(
        backgroundColor: look.canvas,
        appBar: ChatAppBar(
          showBack: !widget.embedded,
          characterId: widget.state.characterFor(widget.pin),
          photoB64: widget.state.photoFor(widget.pin),
          label: widget.state.isPeerTyping(widget.pin)
              ? l10n.t('typingNow')
              : (widget.state.vault.contacts[widget.pin]?.label ?? widget.pin),
          onVoice: () async {
            if (!await PermissionsService().ensureCall(context, video: false)) return;
            await widget.state.startCall(widget.pin, video: false);
            if (context.mounted) {
              Navigator.push(context, MaterialPageRoute(builder: (_) => CallScreen(state: widget.state, pin: widget.pin, video: false)));
            }
          },
          onVideo: () async {
            if (!await PermissionsService().ensureCall(context, video: true)) return;
            await widget.state.startCall(widget.pin, video: true);
            if (context.mounted) {
              Navigator.push(context, MaterialPageRoute(builder: (_) => CallScreen(state: widget.state, pin: widget.pin, video: true)));
            }
          },
          onIdentityTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ChatInfoScreen(state: widget.state, pin: widget.pin)),
          ),
          onMenu: (v) async {
            if (v == 'safety') {
              Navigator.push(context, MaterialPageRoute(builder: (_) => ChatInfoScreen(state: widget.state, pin: widget.pin)));
            } else if (v == 'chatTheme') {
              final chosen = await showChatThemeSheet(context, widget.state.vault.contacts[widget.pin]?.chatTheme);
              if (chosen != null) {
                await widget.state.setContactChatTheme(widget.pin, chosen == 'global' ? null : chosen);
              }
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
                if (context.mounted) _leaveChat();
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
            PopupMenuItem(value: 'chatTheme', child: Text(l10n.t('chatTheme'))),
            PopupMenuItem(value: 'delete', child: Text(l10n.t('wipeChat'))),
          ],
        ),
        body: ChatThemeBackdrop(
          look: widget.state.chatLookFor(widget.pin),
          child: Column(
          children: [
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
                      ? MessageStatusLabel(
                          status: m.status,
                          readReceipts: widget.state.readReceipts,
                          messageId: m.id,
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
                            ? look.accent.withValues(alpha: 0.10)
                            : mine
                                ? look.bubbleOut
                                : look.bubbleIn,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: accent ? look.accent.withValues(alpha: 0.35) : Ark8Theme.line, width: 1),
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
                              borderRadius: BorderRadius.circular(14),
                              child: Image.memory(
                                b64ToBytes(m.mediaB64!),
                                width: 168,
                                gaplessPlayback: true,
                              ),

                            )
                          else
                            Text.rich(
                              TextSpan(
                                children: msnAwareSpans(
                                  m.body,
                                  style: (m.kind == 'ping' || m.kind == 'nudge' ? Ark8Theme.mono : const TextStyle()).copyWith(
                                    color: accent ? Ark8Theme.phosphor : Ark8Theme.text,
                                    fontWeight: accent ? FontWeight.w700 : FontWeight.w400,
                                  ),
                                ),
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
              child: !accepted
                  ? _PendingLinkBanner(state: widget.state, pin: widget.pin)
                  : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                    child: Row(
                      children: [
                        IconButton(
                          key: const ValueKey('composer-attach'),
                          onPressed: () async {
                            final choice = await showAttachSheet(context);
                            if (choice == null || !context.mounted) return;
                            try {
                              if (choice == 'photo' || choice == 'camera') {
                                if (choice == 'camera' && !await PermissionsService().ensureCamera(context)) return;
                                if (!context.mounted) return;
                                if (choice == 'photo' && !await PermissionsService().ensurePhotos(context)) return;
                                if (!context.mounted) return;
                                final bytes = await mediaIo.pickPhotoBytes(
                                  source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
                                );
                                if (bytes == null) return;
                                await widget.state.sendPhoto(widget.pin, bytes);
                              } else if (choice == 'video') {
                                if (!context.mounted) return;
                                if (!await PermissionsService().ensurePhotos(context)) return;
                                if (!context.mounted) return;
                                final bytes = await mediaIo.pickVideoBytes();
                                if (bytes == null) return;
                                await widget.state.sendVideo(widget.pin, bytes);
                              }
                            } catch (e) {
                              widget.state.reportError(e.toString());
                            }
                          },
                          icon: const Icon(Icons.attach_file, color: Ark8Theme.muted),
                        ),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.only(left: 14, right: 4),
                            decoration: BoxDecoration(
                              color: look.bubbleIn,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: look.accent.withValues(alpha: 0.35)),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: input,
                                    decoration: InputDecoration(
                                      hintText: l10n.t('messageHint'),
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  key: const ValueKey('composer-emoji'),
                                  onPressed: () => setState(() => _drawerOpen = !_drawerOpen),
                                  icon: Icon(
                                    _drawerOpen ? Icons.keyboard_alt_outlined : Icons.emoji_emotions_outlined,
                                    color: Ark8Theme.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          key: const ValueKey('composer-send'),
                          onPressed: () async {
                            final text = input.text.trim();
                            if (text.isNotEmpty) {
                              widget.state.sendText(widget.pin, text);
                              input.clear();
                              return;
                            }
                            try {
                              if (_recordingVoice) {
                                final started = _recordStartedAt;
                                final bytes = await mediaIo.stopVoiceRecord();
                                setState(() {
                                  _recordingVoice = false;
                                  _recordStartedAt = null;
                                });
                                if (bytes == null) {
                                  if (context.mounted) widget.state.reportError(Ark8L10n.of(context).t('voiceRecordFailed'));
                                } else {
                                  await widget.state.sendVoiceNote(
                                    widget.pin,
                                    bytes,
                                    durationMs: started == null
                                        ? 1000
                                        : DateTime.now().millisecondsSinceEpoch - started,
                                  );
                                }
                              } else {
                                if (!await PermissionsService().ensureMicrophone(context)) return;
                                if (!context.mounted) return;
                                final started = await mediaIo.startVoiceRecord();
                                if (!started) {
                                  if (context.mounted) widget.state.reportError(Ark8L10n.of(context).t('micFailed'));
                                  return;
                                }
                                setState(() {
                                  _recordingVoice = true;
                                  _recordStartedAt = DateTime.now().millisecondsSinceEpoch;
                                });
                              }
                            } catch (e) {
                              setState(() {
                                _recordingVoice = false;
                                _recordStartedAt = null;
                              });
                              widget.state.reportError(e.toString());
                            }
                          },
                          icon: Icon(
                            input.text.trim().isNotEmpty
                                ? Icons.send_rounded
                                : (_recordingVoice ? Icons.stop_circle_outlined : Icons.mic_none_rounded),
                            color: _recordingVoice ? Ark8Theme.amber : Ark8Theme.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_drawerOpen)
                    MediaDrawer(
                      nudgeQuota: remaining,
                      relayUrl: widget.state.relayUrl,
                      onEmoji: (emoji) {
                        input.text = '${input.text}$emoji';
                        input.selection = TextSelection.collapsed(offset: input.text.length);
                      },
                      onGif: (bytes) async {
                        setState(() => _drawerOpen = false);
                        await widget.state.sendGif(widget.pin, Uint8List.fromList(bytes));
                      },
                      onSticker: (id) async {
                        setState(() => _drawerOpen = false);
                        await widget.state.sendSticker(widget.pin, id);
                      },
                      onEffect: (id) async {
                        setState(() => _drawerOpen = false);
                        if (id == 'nudge') {
                          await widget.state.sendNudge(widget.pin);
                        } else {
                          await widget.state.sendWink(widget.pin, id);
                        }
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
          ),
          ),
          if (_overlayWink != null)
            Positioned.fill(
              child: WinkOverlay(
                key: ValueKey('${_overlayWink!}-${widget.state.nudgeNonce}-${widget.state.winkNonce}'),
                winkId: _overlayWink!,
                characterId: _overlayCharacter ?? widget.state.characterFor(widget.pin),
                shakeSelf: _overlayWink != 'nudge',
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

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.state, this.embedded = false});
  final AppState state;
  final bool embedded;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    unawaited(state.privacy.disableSecureFlag());
    unawaited(state.refreshCosmeticHandle());
  }

  Future<void> _editNickname() async {
    final l10n = Ark8L10n.of(context);
    final controller = TextEditingController(text: state.nickname);
    final next = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l10n.t('nickname')),
        content: TextField(
          controller: controller,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: l10n.t('nicknameHint')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, controller.text), child: Text(l10n.t('save'))),
        ],
      ),
    );
    if (next != null && next.trim().isNotEmpty) await state.setNickname(next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Text(l10n.t('settingsTitle')),
      ),
      body: Ark8FormFrame(
        child: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Ark8Theme.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Ark8Theme.line),
              ),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => _pickCharacter(context),
                    customBorder: const CircleBorder(),
                    child: Ark8ProfileAvatar(
                      characterId: state.characterId,
                      photoB64: state.photoFor(state.identity?.pin ?? ''),
                      size: 64,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: InkWell(
                      onTap: _editNickname,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            state.nickname.isEmpty ? l10n.t('nicknameHint') : state.nickname,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            state.cosmeticHandle.isEmpty ? '@ark8' : state.cosmeticHandle,
                            style: const TextStyle(color: Ark8Theme.muted, fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            state.customStatus.trim().isNotEmpty
                                ? state.customStatus
                                : l10n.t('status_${state.statusPreset}'),
                            style: TextStyle(color: Ark8Theme.amber, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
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
                      trailing: state.languageOverride == 'system' ? Icon(Icons.check, color: Ark8Theme.phosphor) : null,
                      onTap: () => Navigator.pop(context, 'system'),
                    ),
                    for (final code in supportedLanguages)
                      ListTile(
                        title: Text(languageNativeNames[code] ?? code),
                        trailing: state.languageOverride == code ? Icon(Icons.check, color: Ark8Theme.phosphor) : null,
                        onTap: () => Navigator.pop(context, code),
                      ),
                  ],
                ),
              );
              if (chosen != null) await state.setLanguage(chosen);
            },
          ),
          ListTile(
            title: Text(l10n.t('status')),
            subtitle: Text(
              state.customStatus.trim().isNotEmpty
                  ? state.customStatus
                  : l10n.t('status_${state.statusPreset}'),
            ),
            onTap: () => _editStatus(context),
          ),
          ListTile(
            key: const ValueKey('invite-friend-settings'),
            leading: Icon(Icons.person_add_alt_1_outlined, color: Ark8Theme.amber),
            title: Text(l10n.t('inviteFriend')),
            onTap: () => showInviteFriendSheet(context, state),
          ),
          ListTile(
            title: Text(l10n.t('themeAppearance')),
            subtitle: Text(l10n.t('theme_${state.appThemeId}')),
            onTap: () async {
              final chosen = await showAppThemeSheet(context, state.appThemeId);
              if (chosen != null) await state.setAppTheme(chosen);
            },
          ),
          ListTile(
            title: Text(l10n.t('chatThemeGlobal')),
            subtitle: Text(l10n.t('chatLook_${state.globalChatThemeId}')),
            onTap: () async {
              final chosen = await showChatThemeSheet(context, state.globalChatThemeId, allowGlobal: false);
              if (chosen != null) await state.setGlobalChatTheme(chosen);
            },
          ),
          SwitchListTile(
            key: const ValueKey('settings-notifications'),
            title: Text(l10n.t('notifications')),
            subtitle: Text(l10n.t('notificationsHint')),
            value: state.notificationsEnabled,
            onChanged: (v) => state.setNotifications(enabled: v),
          ),
          SwitchListTile(
            key: const ValueKey('settings-hide-preview'),
            title: Text(l10n.t('hideNotificationPreview')),
            subtitle: Text(l10n.t('hideNotificationPreviewHint')),
            value: state.hideNotificationPreview,
            onChanged: state.notificationsEnabled ? (v) => state.setNotifications(hidePreview: v) : null,
          ),
          ListTile(
            title: Text(l10n.t('privacy')),
            subtitle: Text(l10n.t('privacySubtitle')),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => PrivacySettingsScreen(state: state)),
            ),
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
                if (context.mounted && !widget.embedded) Navigator.pop(context);
              }
            },
          ),
        ],
        ),
      ),
        );
      },
    );
  }

  Future<void> _editStatus(BuildContext context) async {
    final l10n = Ark8L10n.of(context);
    final custom = TextEditingController(text: state.customStatus);
    var preset = state.statusPreset;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Ark8Theme.surface,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(sheetContext).viewInsets.bottom),
          child: StatefulBuilder(
            builder: (context, setSheet) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.t('status'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  for (final value in const ['available', 'busy', 'dnd', 'invisible'])
                    ListTile(
                      title: Text(l10n.t('status_$value')),
                      trailing: preset == value ? Icon(Icons.check, color: Ark8Theme.amber) : null,
                      onTap: () => setSheet(() => preset = value),
                    ),
                  TextField(
                    controller: custom,
                    maxLength: 40,
                    decoration: InputDecoration(labelText: l10n.t('customStatus')),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(sheetContext, true),
                    child: Text(l10n.t('save')),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
    if (saved == true) {
      await state.setStatus(preset: preset, custom: custom.text);
    }
  }

  Future<void> _pickCharacter(BuildContext context) async {
    final l10n = Ark8L10n.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Ark8Theme.surface,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AvatarModeToggle(
                mode: state.avatarMode,
                photoB64: state.profilePhotoB64,
                characterId: state.characterId,
                onMode: (mode) async {
                  if (mode == 'photo') {
                    final raw = await MediaIo().pickProfilePhotoBytes();
                    if (raw == null || !sheetContext.mounted) return;
                    final photo = await Navigator.push<String>(
                      sheetContext,
                      MaterialPageRoute(builder: (_) => ProfileCropScreen(bytes: raw)),
                    );
                    if (photo != null) await state.setProfilePhoto(photo);
                  } else {
                    await state.setAvatarMode('robot');
                  }
                },
              ),
              const SizedBox(height: 16),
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

class PrivacySettingsScreen extends StatelessWidget {
  const PrivacySettingsScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: Text(l10n.t('privacySecurity'))),
          body: ListView(
            children: [
              SwitchListTile(
                title: Text(l10n.t('biometricLock')),
                subtitle: state.lockError == null ? null : Text(state.lockError!, style: const TextStyle(color: Ark8Theme.danger)),
                value: state.biometricEnabled,
                onChanged: state.setBiometric,
              ),
              ListTile(
                title: Text(l10n.t('autoLock')),
                subtitle: Text(state.autoLockSeconds == 0 ? l10n.t('autoLockImmediate') : l10n.fill('autoLockSeconds', {'seconds': '${state.autoLockSeconds}'})),
                onTap: () async {
                  final next = await showModalBottomSheet<int>(
                    context: context,
                    backgroundColor: Ark8Theme.surface,
                    builder: (ctx) => SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final seconds in const [0, 30, 60, 300])
                            ListTile(
                              title: Text(seconds == 0 ? l10n.t('autoLockImmediate') : l10n.fill('autoLockSeconds', {'seconds': '$seconds'})),
                              onTap: () => Navigator.pop(ctx, seconds),
                            ),
                        ],
                      ),
                    ),
                  );
                  if (next != null) await state.setAutoLockSeconds(next);
                },
              ),
              SwitchListTile(
                title: Text(l10n.t('onlineStatus')),
                subtitle: Text(l10n.t('onlineStatusHint')),
                value: state.shareOnlineStatus,
                onChanged: (v) => state.setPrivacy(shareOnlineStatus: v),
              ),
              SwitchListTile(
                title: Text(l10n.t('lastSeen')),
                subtitle: Text(l10n.t('lastSeenHint')),
                value: state.shareLastSeen,
                onChanged: (v) => state.setPrivacy(shareLastSeen: v),
              ),
              SwitchListTile(
                title: Text(l10n.t('readReceipts')),
                value: state.readReceipts,
                onChanged: (v) => state.setPrivacy(readReceipts: v),
              ),
              SwitchListTile(
                title: Text(l10n.t('typingIndicator')),
                value: state.typingIndicator,
                onChanged: (v) => state.setPrivacy(typingIndicator: v),
              ),
              SwitchListTile(
                title: Text(l10n.t('callsFromContactsOnly')),
                value: state.callsFromContactsOnly,
                onChanged: (v) => state.setPrivacy(callsFromContactsOnly: v),
              ),
              SwitchListTile(
                title: Text(l10n.t('chatScreenshotProtection')),
                subtitle: Text(l10n.t('chatScreenshotProtectionHint')),
                value: state.chatScreenshotProtection,
                onChanged: (v) => state.setPrivacy(chatScreenshotProtection: v),
              ),
              ListTile(
                title: Text(l10n.t('e2eeVerified')),
                subtitle: Text(l10n.t('e2eeInfo')),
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
                  if (ok == true) await state.panicWipe();
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

Future<String?> showAppThemeSheet(BuildContext context, String current) {
  final l10n = Ark8L10n.of(context);
  const ids = ['obsidian_amber', 'night_sapphire', 'emerald_dark', 'burgundy_velvet', 'oled_black'];
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Ark8Theme.surface,
    builder: (_) => ListView(
      shrinkWrap: true,
      children: [
        for (final id in ids)
          ListTile(
            leading: CircleAvatar(backgroundColor: ark8Palettes[id]!.accent, radius: 12),
            title: Text(l10n.t('theme_$id')),
            subtitle: Text(id, style: TextStyle(color: ark8Palettes[id]!.accent, fontSize: 11)),
            trailing: current == id ? Icon(Icons.check, color: Ark8Theme.amber) : null,
            onTap: () => Navigator.pop(context, id),
          ),
      ],
    ),
  );
}

Future<String?> showChatThemeSheet(BuildContext context, String? current, {bool allowGlobal = true}) {
  final l10n = Ark8L10n.of(context);
  const ids = ['amber', 'sapphire', 'emerald', 'burgundy', 'oled'];
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Ark8Theme.surface,
    builder: (_) => ListView(
      shrinkWrap: true,
      children: [
        if (allowGlobal)
          ListTile(
            title: Text(l10n.t('chatThemeUseGlobal')),
            trailing: current == null ? Icon(Icons.check, color: Ark8Theme.amber) : null,
            onTap: () => Navigator.pop(context, 'global'),
          ),
        for (final id in ids)
          ListTile(
            leading: CircleAvatar(backgroundColor: resolveChatLook(id).accent, radius: 10),
            title: Text(l10n.t('chatLook_$id')),
            trailing: current == id ? Icon(Icons.check, color: Ark8Theme.amber) : null,
            onTap: () => Navigator.pop(context, id),
          ),
      ],
    ),
  );
}

class ChatInfoScreen extends StatelessWidget {
  const ChatInfoScreen({super.key, required this.state, required this.pin});
  final AppState state;
  final String pin;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final contact = state.vault.contacts[pin];
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('chatInfo'))),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(child: Ark8ProfileAvatar(characterId: state.characterFor(pin), photoB64: state.photoFor(pin), size: 84)),
          const SizedBox(height: 12),
          Text(contact?.label ?? pin, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(pin, textAlign: TextAlign.center, style: Ark8Theme.mono.copyWith(color: Ark8Theme.muted)),
          const SizedBox(height: 24),
          _EncryptionBadge(state: state, pin: pin),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SafetyScreen(state: state, pin: pin))),
            child: Text(l10n.t('safetyNumber')),
          ),
        ],
      ),
    );
  }
}

class _EncryptionBadge extends StatelessWidget {
  const _EncryptionBadge({required this.state, required this.pin});
  final AppState state;
  final String pin;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return FutureBuilder<List<String>>(
      future: state.emojiSasFor(pin),
      builder: (context, snap) {
        final emojis = snap.data ?? const <String>[];
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Ark8Theme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Ark8Theme.line),
          ),
          child: Column(
            children: [
              Text(l10n.t('e2eeVerified'), style: const TextStyle(color: Ark8Theme.muted, fontSize: 12, letterSpacing: 0.4)),
              const SizedBox(height: 8),
              Text(emojis.isEmpty ? '····' : emojis.join('  '), style: const TextStyle(fontSize: 28)),
            ],
          ),
        );
      },
    );
  }
}

class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.state, required this.pin, required this.video});
  final AppState state;
  final String pin;
  final bool video;
  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final _local = RTCVideoRenderer();
  final _remote = RTCVideoRenderer();
  Timer? _tick;
  StreamSubscription? _remoteSub;
  bool _ready = false;
  Offset _pip = const Offset(16, 48);

  @override
  void initState() {
    super.initState();
    widget.state.callMinimized = false;
    unawaited(_setup());
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _setup() async {
    await _local.initialize();
    await _remote.initialize();
    _local.srcObject = widget.state.calls.local;
    _remote.srcObject = widget.state.calls.remote;
    _remoteSub = widget.state.calls.remoteStream.listen((stream) {
      _remote.srcObject = stream;
      if (mounted) setState(() {});
    });
    if (mounted) setState(() => _ready = true);
  }

  @override
  void dispose() {
    _tick?.cancel();
    _remoteSub?.cancel();
    _local.srcObject = null;
    _remote.srcObject = null;
    unawaited(_local.dispose());
    unawaited(_remote.dispose());
    super.dispose();
  }

  String _elapsed() {
    final start = widget.state.callStartedAt;
    if (start == null) return '00:00';
    final sec = ((DateTime.now().millisecondsSinceEpoch - start) / 1000).floor().clamp(0, 359999);
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final pin = widget.pin.isEmpty ? (widget.state.activeCallPin ?? '') : widget.pin;
    return Scaffold(
      backgroundColor: Ark8Theme.canvas,
      body: Stack(
        children: [
          if (widget.video && _ready)
            Positioned.fill(child: RTCVideoView(_remote, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover))
          else
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Ark8ProfileAvatar(
                    characterId: widget.state.characterFor(pin),
                    photoB64: widget.state.photoFor(pin),
                    size: 96,
                    glow: true,
                  ),
                  const SizedBox(height: 16),
                  Text(widget.state.contactLabel(pin), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(_elapsed(), style: Ark8Theme.mono.copyWith(color: Ark8Theme.amber)),
                ],
              ),
            ),
          if (widget.video && _ready)
            Positioned(
              left: _pip.dx,
              top: _pip.dy,
              child: GestureDetector(
                onPanUpdate: (d) => setState(() => _pip += d.delta),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(width: 110, height: 160, child: RTCVideoView(_local, mirror: true)),
                ),
              ),
            ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: IconButton(
                onPressed: () {
                  widget.state.setCallMinimized(true);
                  if (Navigator.of(context).canPop()) Navigator.pop(context);
                },
                icon: const Icon(Icons.keyboard_arrow_down, color: Ark8Theme.text),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      onPressed: () => widget.state.calls.setMuted(!widget.state.calls.muted),
                      icon: Icon(widget.state.calls.muted ? Icons.mic_off : Icons.mic, color: Ark8Theme.text),
                    ),
                    IconButton(
                      onPressed: () => widget.state.calls.setSpeaker(!widget.state.calls.speakerOn),
                      icon: Icon(widget.state.calls.speakerOn ? Icons.volume_up : Icons.hearing, color: Ark8Theme.text),
                    ),
                    if (widget.video)
                      IconButton(
                        onPressed: () => widget.state.calls.flipCamera(),
                        icon: const Icon(Icons.cameraswitch, color: Ark8Theme.text),
                      ),
                    FloatingActionButton(
                      backgroundColor: Ark8Theme.danger,
                      onPressed: () async {
                        await widget.state.hangup(pin);
                        if (context.mounted && Navigator.of(context).canPop()) Navigator.pop(context);
                      },
                      child: const Icon(Icons.call_end, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (widget.video)
            SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text('${widget.state.contactLabel(pin)}  ${_elapsed()}', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class IncomingCallScreen extends StatelessWidget {
  const IncomingCallScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final pin = state.incomingCallFrom ?? '';
    return Material(
      color: Ark8Theme.canvas,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 36, 24, 28),
          child: Column(
            children: [
              Text(
                state.incomingVideo ? l10n.t('incomingVideoCall') : l10n.t('incomingVoiceCall'),
                style: TextStyle(color: Ark8Theme.amber, fontWeight: FontWeight.w700, letterSpacing: 0.6),
              ),
              const Spacer(),
              _PulseAvatar(characterId: state.characterFor(pin), photoB64: state.photoFor(pin)),
              const SizedBox(height: 20),
              Text(state.contactLabel(pin), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(l10n.t('e2eeVerified'), style: const TextStyle(color: Ark8Theme.muted)),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _CallRoundButton(
                    color: Ark8Theme.danger,
                    icon: Icons.call_end,
                    label: l10n.t('declineContact'),
                    onTap: () => state.rejectCall(),
                  ),
                  _CallRoundButton(
                    color: Ark8Theme.emerald,
                    icon: Icons.call,
                    label: l10n.t('accept'),
                    onTap: () async {
                      if (!await PermissionsService().ensureCall(context, video: state.incomingVideo)) return;
                      final video = state.incomingVideo;
                      await state.acceptCall();
                      final active = state.activeCallPin;
                      if (active == null || !context.mounted) return;
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => CallScreen(state: state, pin: active, video: video)));
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ActiveCallBar extends StatelessWidget {
  const ActiveCallBar({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final pin = state.activeCallPin ?? '';
    return SafeArea(
      bottom: false,
      child: Material(
        color: Ark8Theme.surfaceAlt,
        child: ListTile(
          onTap: () {
            state.setCallMinimized(false);
            Navigator.push(context, MaterialPageRoute(builder: (_) => CallScreen(state: state, pin: pin, video: state.activeCallVideo)));
          },
          leading: const Icon(Icons.call, color: Ark8Theme.emerald),
          title: Text(state.contactLabel(pin)),
          subtitle: Text(l10n.t('returnToCall')),
          trailing: IconButton(
            onPressed: () => state.hangup(pin),
            icon: const Icon(Icons.call_end, color: Ark8Theme.danger),
          ),
        ),
      ),
    );
  }
}

class _PulseAvatar extends StatefulWidget {
  const _PulseAvatar({required this.characterId, this.photoB64});
  final String characterId;
  final String? photoB64;
  @override
  State<_PulseAvatar> createState() => _PulseAvatarState();
}

class _PulseAvatarState extends State<_PulseAvatar> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final t = _pulse.value;
        return SizedBox(
          width: 168,
          height: 168,
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (final delay in [0.0, 0.33, 0.66])
                Container(
                  width: 96 + 72 * ((t + delay) % 1),
                  height: 96 + 72 * ((t + delay) % 1),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Ark8Theme.amber.withValues(alpha: 1 - ((t + delay) % 1)), width: 2),
                  ),
                ),
              Ark8ProfileAvatar(characterId: widget.characterId, photoB64: widget.photoB64, size: 96, glow: true),
            ],
          ),
        );
      },
    );
  }
}

class _CallRoundButton extends StatelessWidget {
  const _CallRoundButton({required this.color, required this.icon, required this.label, required this.onTap});
  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: CircleAvatar(radius: 34, backgroundColor: color, child: Icon(icon, color: Colors.white, size: 30)),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Ark8Theme.muted)),
      ],
    );
  }
}

// keep clipboard available for PIN copy later
void copyPin(String pin) => Clipboard.setData(ClipboardData(text: pin));

String inviteFriendText(Ark8L10n l10n, AppState state) {
  final pin = state.rotatingPin ?? state.identity?.pin ?? '';
  return l10n.fill('inviteFriendMessage', {'pin': pin});
}

Future<void> showInviteFriendSheet(BuildContext context, AppState state) async {
  final l10n = Ark8L10n.of(context);
  final pin = state.rotatingPin ?? state.identity?.pin ?? '';
  final message = inviteFriendText(l10n, state);
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Ark8Theme.surface,
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.t('inviteFriend'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(message, style: const TextStyle(color: Ark8Theme.muted, height: 1.4)),
              const SizedBox(height: 8),
              Text(pin, textAlign: TextAlign.center, style: Ark8Theme.mono.copyWith(fontSize: 22, color: Ark8Theme.amber, letterSpacing: 1.4)),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('invite-share'),
                onPressed: () async {
                  try {
                    await SharePlus.instance.share(ShareParams(text: message));
                  } catch (_) {
                    await Clipboard.setData(ClipboardData(text: message));
                    if (sheetContext.mounted) {
                      ScaffoldMessenger.of(sheetContext).showSnackBar(SnackBar(content: Text(l10n.t('inviteCopied'))));
                    }
                  }
                },
                icon: const Icon(Icons.ios_share),
                label: Text(l10n.t('shareInvite')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('invite-copy'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: message));
                  if (sheetContext.mounted) {
                    Navigator.pop(sheetContext);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.t('inviteCopied'))));
                  }
                },
                icon: const Icon(Icons.copy),
                label: Text(l10n.t('copyInvite')),
              ),
            ],
          ),
        ),
      );
    },
  );
}
