import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

String _avatarFallbackAsset(int? avatarIndex) {
  return avatarIndex != null && avatarIndex >= 1 && avatarIndex <= 12
      ? 'assets/avatars/avatar_${avatarIndex.toString().padLeft(2, '0')}.png'
      : 'assets/profile_default.png';
}

Widget _fallbackAvatar(int? avatarIndex) {
  return Image.asset(
    _avatarFallbackAsset(avatarIndex),
    fit: BoxFit.cover,
    errorBuilder: (_, __, ___) =>
        Image.asset('assets/profile_default.png', fit: BoxFit.cover),
  );
}

Widget profileWidget({String? imageUrl, File? image, int? avatarIndex}) {
  if (image != null) {
    return Image.file(image, fit: BoxFit.cover);
  }

  final url = (imageUrl ?? '').trim();
  if (url.isEmpty) return _fallbackAvatar(avatarIndex);

  return CachedNetworkImage(
    imageUrl: url,
    fit: BoxFit.cover,
    // Keep the previous frame when the URL changes and avoid cross-fade
    // flashes in frequently rebuilt chat/profile widgets.
    useOldImageOnUrlChange: true,
    fadeInDuration: Duration.zero,
    fadeOutDuration: Duration.zero,
    placeholder: (_, __) => _fallbackAvatar(avatarIndex),
    errorWidget: (_, __, ___) => _fallbackAvatar(avatarIndex),
  );
}
