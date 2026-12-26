const maxRetentionSeconds = 86400;
const maxRetentionMs = maxRetentionSeconds * 1000;
const disappearChoicesSeconds = [30, 300, 3600, 21600, 86400];
const defaultDisappearSeconds = maxRetentionSeconds;

int clampDisappearSeconds(int? value) {
  if (value == null || value <= 0) return defaultDisappearSeconds;
  return value > maxRetentionSeconds ? maxRetentionSeconds : value;
}

int expiresAtMs(int createdAtMs, [int disappearSeconds = defaultDisappearSeconds]) {
  return createdAtMs + clampDisappearSeconds(disappearSeconds) * 1000;
}

bool isExpired(int expiresAt, [int? now]) {
  return (now ?? DateTime.now().millisecondsSinceEpoch) >= expiresAt;
}

bool isOlderThanMaxRetention(int createdAtMs, [int? now]) {
  return (now ?? DateTime.now().millisecondsSinceEpoch) - createdAtMs >= maxRetentionMs;
}
