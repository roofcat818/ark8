const maxRetentionSeconds = 86400;
const maxRetentionMs = maxRetentionSeconds * 1000;
const maxUnreadRetentionSeconds = 8 * maxRetentionSeconds;
const maxUnreadRetentionMs = maxUnreadRetentionSeconds * 1000;
const lateOpenTtlSeconds = 8 * 60;
const lateOpenTtlMs = lateOpenTtlSeconds * 1000;
const disappearChoicesSeconds = [30, 300, 3600, 21600, 86400];
const defaultDisappearSeconds = maxRetentionSeconds;

int clampDisappearSeconds(int? value) {
  if (value == null || value <= 0) return defaultDisappearSeconds;
  return value > maxRetentionSeconds ? maxRetentionSeconds : value;
}

int expiresAtMs(int createdAtMs, [int disappearSeconds = defaultDisappearSeconds]) {
  return createdAtMs + clampDisappearSeconds(disappearSeconds) * 1000;
}

int unreadExpiresAtMs(int createdAtMs) => createdAtMs + maxUnreadRetentionMs;

bool isExpired(int expiresAt, [int? now]) {
  return (now ?? DateTime.now().millisecondsSinceEpoch) >= expiresAt;
}

bool isOlderThanMaxRetention(int createdAtMs, [int? now]) {
  return (now ?? DateTime.now().millisecondsSinceEpoch) - createdAtMs >= maxRetentionMs;
}

bool isOlderThanUnreadRetention(int createdAtMs, [int? now]) {
  return (now ?? DateTime.now().millisecondsSinceEpoch) - createdAtMs >= maxUnreadRetentionMs;
}

bool isLateOpen(int sentAtMs, int openedAtMs) => openedAtMs - sentAtMs > maxRetentionMs;

int lateOpenWipeAtMs(int openedAtMs) => openedAtMs + lateOpenTtlMs;

String formatCountdown(int remainingMs) {
  final total = (remainingMs / 1000).ceil().clamp(0, lateOpenTtlSeconds);
  final minutes = total ~/ 60;
  final seconds = total % 60;
  return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
}
