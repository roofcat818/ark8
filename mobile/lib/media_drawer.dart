import 'package:material_ui/material_ui.dart';

import 'crypto/sticker.dart';
import 'l10n/ark8_l10n.dart';
import 'msn_emoticon.dart';
import 'services/gif_channel.dart';
import 'sticker_view.dart';
import 'theme.dart';

const ark8Emoji = [
  '😀', '😁', '😂', '😊', '😍', '😘', '😎', '🤔',
  '😴', '😢', '😡', '👍', '👎', '👏', '🙏', '🔥',
  '✨', '💧', '🎯', '🛡️', '🛰️', '⚓', '🟢', '⬛',
  '❤️', '🎉', '😇', '🤗', '🤩', '😏', '😬', '🙌',
];

const ark8EmojiCategories = <String, List<String>>{
  'emojiSmileys': ['😀', '😁', '😂', '😊', '😍', '😘', '😎', '🤔', '😴', '😢', '😡', '😇', '🤗', '🤩', '😏', '😬', '🥳', '😮', '😅', '🙂'],
  'emojiGestures': ['👍', '👎', '👏', '🙏', '🙌', '👋', '🤝', '✌️', '🤞', '👊', '💪', '🫶'],
  'emojiHearts': ['❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '💔', '💕', '💖', '💗'],
  'emojiReactions': ['🔥', '✨', '🎉', '💯', '👀', '💀', '😈', '👻', '💥', '⭐', '🌈', '⚡'],
  'emojiObjects': ['💧', '🎯', '🛡️', '🛰️', '⚓', '🟢', '⬛', '🎁', '📷', '🎵', '☕', '🌙'],
};

enum MediaDrawerTab { emoji, gif, sticker, effect }

class MediaDrawer extends StatefulWidget {
  const MediaDrawer({
    super.key,
    required this.nudgeQuota,
    required this.onEmoji,
    required this.onGif,
    required this.onSticker,
    required this.onEffect,
    required this.relayUrl,
    this.initialTab = MediaDrawerTab.emoji,
  });

  final String nudgeQuota;
  final ValueChanged<String> onEmoji;
  final ValueChanged<List<int>> onGif;
  final ValueChanged<String> onSticker;
  final ValueChanged<String> onEffect;
  final String relayUrl;
  final MediaDrawerTab initialTab;

  @override
  State<MediaDrawer> createState() => _MediaDrawerState();
}

class _MediaDrawerState extends State<MediaDrawer> {
  late MediaDrawerTab _tab = widget.initialTab;
  String _query = '';
  String _gifQuery = '';
  String _stickerPack = 'robots';
  late final GifChannel _gifs = GifChannel(relayUrl: widget.relayUrl);
  List<GifChannelItem> _gifItems = [];
  bool _gifLoading = true;

  @override
  void initState() {
    super.initState();
    _gifItems = _gifs.fallbackPack();
    _reloadGifs();
  }

  Future<void> _reloadGifs() async {
    setState(() => _gifLoading = true);
    final items = _gifQuery.trim().isEmpty ? await _gifs.trending() : await _gifs.search(_gifQuery);
    if (!mounted) return;
    setState(() {
      _gifItems = items.isEmpty ? _gifs.fallbackPack() : items;
      _gifLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Container(
      key: const ValueKey('media-drawer'),
      height: 420,
      decoration: BoxDecoration(
        color: Ark8Theme.surface,
        border: Border(top: BorderSide(color: Ark8Theme.line)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _tabButton(MediaDrawerTab.emoji, l10n.t('emoji'), 'media-tab-emoji'),
              _tabButton(MediaDrawerTab.gif, l10n.t('gif'), 'media-tab-gif'),
              _tabButton(MediaDrawerTab.sticker, l10n.t('sticker'), 'media-tab-sticker'),
              _tabButton(MediaDrawerTab.effect, l10n.t('efekt'), 'media-tab-efekt'),
            ],
          ),
          const Divider(height: 1),
          Expanded(child: _body(l10n)),
        ],
      ),
    );
  }

  Widget _tabButton(MediaDrawerTab tab, String label, String keyName) {
    final active = _tab == tab;
    return Expanded(
      child: InkWell(
        key: ValueKey(keyName),
        onTap: () => setState(() => _tab = tab),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: active ? Ark8Theme.amber : Colors.transparent, width: 2),
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Roboto',
              color: active ? Ark8Theme.text : Ark8Theme.muted,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(Ark8L10n l10n) {
    switch (_tab) {
      case MediaDrawerTab.emoji:
        return _emojiBody(l10n);
      case MediaDrawerTab.gif:
        return _gifBody(l10n);
      case MediaDrawerTab.sticker:
        return _stickerBody(l10n);
      case MediaDrawerTab.effect:
        return _effectBody(l10n);
    }
  }

  Widget _emojiBody(Ark8L10n l10n) {
    final q = _query.trim();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: TextField(
            key: const ValueKey('emoji-search'),
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: l10n.t('searchEmoji'),
              prefixIcon: const Icon(Icons.search, color: Ark8Theme.muted, size: 18),
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            children: [
              _sectionLabel(l10n.t('msnClassic')),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final code in msnClassicCodes)
                    if (q.isEmpty || code.contains(q))
                      InkWell(
                        key: ValueKey('msn-$code'),
                        onTap: () => widget.onEmoji(code),
                        child: MsnEmoticon(code: code, size: 32),
                      ),
                ],
              ),
              const SizedBox(height: 10),
              _sectionLabel(l10n.t('modernEmoji')),
              for (final entry in ark8EmojiCategories.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 4),
                  child: Text(l10n.t(entry.key), style: const TextStyle(color: Ark8Theme.muted, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 8,
                  children: [
                    for (final e in entry.value.where((e) => q.isEmpty || e.contains(q)))
                      InkWell(
                        onTap: () => widget.onEmoji(e),
                        child: Center(
                          child: Text(e, style: const TextStyle(fontSize: 22, fontFamilyFallback: ['Noto Color Emoji'])),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _gifBody(Ark8L10n l10n) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: TextField(
            key: const ValueKey('gif-search'),
            onSubmitted: (v) {
              _gifQuery = v;
              _reloadGifs();
            },
            onChanged: (v) => _gifQuery = v,
            decoration: InputDecoration(
              hintText: l10n.t('searchGif'),
              prefixIcon: const Icon(Icons.search, color: Ark8Theme.muted, size: 18),
              isDense: true,
            ),
          ),
        ),
        if (_gifLoading)
          LinearProgressIndicator(minHeight: 2, color: Ark8Theme.amber, backgroundColor: Ark8Theme.line),
        Expanded(
          child: GridView.count(
            padding: const EdgeInsets.all(12),
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.35,
            children: [
              for (final card in _gifItems)
                InkWell(
                  key: ValueKey('gif-${card.id}'),
                  onTap: () => widget.onGif(card.bytes),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: ColoredBox(
                      color: Ark8Theme.surfaceAlt,
                      child: Image.memory(card.bytes, fit: BoxFit.cover, gaplessPlayback: true),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _stickerBody(Ark8L10n l10n) {
    final packs = <(String, String)>[
      ('robots', l10n.t('stickerPackRobots')),
      ('retro', l10n.t('stickerPackRetro')),
      ('daily', l10n.t('stickerPackDaily')),
    ];
    final ids = stickerPackIds(_stickerPack);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: Row(
            children: [
              for (final pack in packs)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: InkWell(
                      key: ValueKey('sticker-pack-${pack.$1}'),
                      onTap: () => setState(() => _stickerPack = pack.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: _stickerPack == pack.$1 ? Ark8Theme.amber.withValues(alpha: 0.16) : Ark8Theme.surfaceAlt,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: _stickerPack == pack.$1 ? Ark8Theme.amber : Ark8Theme.line),
                        ),
                        child: Text(
                          pack.$2,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _stickerPack == pack.$1 ? Ark8Theme.amber : Ark8Theme.muted,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: GridView.count(
            padding: const EdgeInsets.all(12),
            crossAxisCount: 4,
            children: [
              for (final id in ids)
                InkWell(
                  key: ValueKey('sticker-$id'),
                  onTap: () => widget.onSticker(id),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Ark8Sticker(stickerId: id, size: 68),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _effectBody(Ark8L10n l10n) {
    final effects = <(String, String)>[
      ('nudge', l10n.t('nudgeEffect')),
      ('kiss', l10n.t('kiss')),
      ('water_balloon', l10n.t('waterBalloon')),
      ('hug', l10n.t('hug')),
      ('knock', l10n.t('knock')),
      ('high_five', l10n.t('highFive')),
      ('shhh', l10n.t('shhh')),
      ('wink', l10n.t('winkEffect')),
    ];
    return GridView.count(
      padding: const EdgeInsets.all(12),
      crossAxisCount: 2,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 2.6,
      children: [
        for (final effect in effects)
          InkWell(
            key: ValueKey('effect-${effect.$1}'),
            onTap: () => widget.onEffect(effect.$1),
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Ark8Theme.surfaceAlt,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Ark8Theme.line),
              ),
              child: Text(
                effect.$2,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Roboto',
                  color: Ark8Theme.text,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: TextStyle(color: Ark8Theme.amber, fontSize: 12, fontWeight: FontWeight.w800)),
    );
  }
}
