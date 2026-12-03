import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter/material.dart';

/// Keep avatar image files on disk for a long time so they remain available
/// after temporary network loss and app restarts.
class AvatarDiskCache {
  static final CacheManager instance = CacheManager(
    Config(
      'egymt_avatar_cache_v1',
      stalePeriod: const Duration(days: 3650),
      maxNrOfCacheObjects: 3000,
    ),
  );
}

/// Stable local avatar fallback for profiles that predate the avatarIndex field.
/// The same UID always maps to the same bundled image on every device.
int? avatarIndexForUserId(String? userId) {
  final value = (userId ?? '').trim();
  if (value.isEmpty) return null;
  var hash = 0;
  for (final unit in value.codeUnits) {
    hash = ((hash * 31) + unit) & 0x7fffffff;
  }
  return (hash % 12) + 1;
}

String _fallbackAsset(int? avatarIndex) =>
    avatarIndex != null && avatarIndex >= 1 && avatarIndex <= 12
      ? 'assets/avatars/avatar_${avatarIndex.toString().padLeft(2, '0')}.png'
      : 'assets/profile_default.png';

Widget _fallbackAvatar(int? avatarIndex) => Image.asset(
  _fallbackAsset(avatarIndex), fit: BoxFit.cover,
  errorBuilder: (_, __, ___) => Image.asset('assets/profile_default.png', fit: BoxFit.cover),
);

Widget profileWidget({
  String? imageUrl,
  File? image,
  int? avatarIndex,
  int? fallbackAvatarIndex,
  String? cacheKey,
}) {
  if (image != null) return Image.file(image, fit: BoxFit.cover);
  // An explicitly selected avatar always wins over a remote profile photo.
  if (avatarIndex != null && avatarIndex >= 1 && avatarIndex <= 12) {
    return _fallbackAvatar(avatarIndex);
  }
  final fallback = fallbackAvatarIndex != null &&
          fallbackAvatarIndex >= 1 &&
          fallbackAvatarIndex <= 12
      ? fallbackAvatarIndex
      : null;
  final url = (imageUrl ?? '').trim();
  if (url.isEmpty) return _fallbackAvatar(fallback);

  return CachedNetworkImage(
    imageUrl: url,
    cacheKey: cacheKey,
    cacheManager: AvatarDiskCache.instance,
    fit: BoxFit.cover,
    useOldImageOnUrlChange: true,
    fadeInDuration: Duration.zero,
    fadeOutDuration: Duration.zero,
    placeholder: (_, __) => _fallbackAvatar(fallback),
    errorWidget: (_, __, ___) => _fallbackAvatar(fallback),
  );
}
