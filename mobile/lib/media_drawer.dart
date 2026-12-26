import 'package:material_ui/material_ui.dart';

import 'crypto/gif_codec.dart';
import 'crypto/sticker.dart';
import 'l10n/ark8_l10n.dart';
import 'sticker_view.dart';
import 'theme.dart';

const ark8Emoji = [
  '😀', '😁', '😂', '😊', '😍', '😘', '😎', '🤔',
  '😴', '😢', '😡', '👍', '👎', '👏', '🙏', '🔥',
  '✨', '💧', '🎯', '🛡️', '🛰️', '⚓', '🟢', '⬛',
  '❤️', '🎉', '😇', '🤗', '🤩', '😏', '😬', '🙌',
];

enum MediaDrawerTab { emoji, gif, sticker, effect }

class MediaDrawer extends StatefulWidget {
  const MediaDrawer({
    super.key,
    required this.nudgeQuota,
    required this.onEmoji,
    required this.onGif,
    required this.onSticker,
    required this.onEffect,
    this.initialTab = MediaDrawerTab.emoji,
  });

  final String nudgeQuota;
  final ValueChanged<String> onEmoji;
  final ValueChanged<List<int>> onGif;
  final ValueChanged<String> onSticker;
  final ValueChanged<String> onEffect;
  final MediaDrawerTab initialTab;

  @override
  State<MediaDrawer> createState() => _MediaDrawerState();
}

class _MediaDrawerState extends State<MediaDrawer> {
  late MediaDrawerTab _tab = widget.initialTab;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Container(
      key: const ValueKey('media-drawer'),
      height: 368,
      decoration: const BoxDecoration(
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
        final items = ark8Emoji.where((e) => _query.isEmpty || e.contains(_query)).toList();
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
              child: GridView.count(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                crossAxisCount: 8,
                children: [
                  for (final e in items)
                    InkWell(
                      onTap: () => widget.onEmoji(e),
                      child: Center(
                        child: Text(
                          e,
                          style: const TextStyle(fontSize: 22, fontFamilyFallback: ['Noto Color Emoji']),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      case MediaDrawerTab.gif:
        final cards = ark8GifCards();
        return GridView.count(
          padding: const EdgeInsets.all(12),
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.35,
          children: [
            for (final card in cards)
              InkWell(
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
        );
      case MediaDrawerTab.sticker:
        return GridView.count(
          padding: const EdgeInsets.all(12),
          crossAxisCount: 4,
          children: [
            for (final id in stickerIds)
              InkWell(
                onTap: () => widget.onSticker(id),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Ark8Sticker(stickerId: id, size: 64),
                ),
              ),
          ],
        );
      case MediaDrawerTab.effect:
        final effects = <(String, String)>[
          ('nudge', '${l10n.t('nudgeEffect')} (${widget.nudgeQuota})'),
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
                onTap: widget.nudgeQuota.startsWith('0/') && effect.$1 == 'nudge'
                    ? null
                    : () => widget.onEffect(effect.$1),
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
  }
}
