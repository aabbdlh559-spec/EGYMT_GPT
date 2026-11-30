import 'dart:io';

import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/profile_widget.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';

/// EGYMT mark: an orange tile with a black "E", optionally followed by the wordmark.
class EgymtLogo extends StatelessWidget {
  final double size;
  final bool showWordmark;

  const EgymtLogo({Key? key, this.size = 40, this.showWordmark = false})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final mark = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: egOrange,
        borderRadius: BorderRadius.circular(size * 0.26),
      ),
      child: Text(
        'E',
        style: TextStyle(
          color: Colors.black,
          fontSize: size * 0.58,
          fontWeight: FontWeight.w900,
          height: 1.0,
        ),
      ),
    );
    if (!showWordmark) return mark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(width: size * 0.3),
        Text(
          'EGYMT',
          style: TextStyle(
            color: egText,
            fontSize: size * 0.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 2.5,
          ),
        ),
      ],
    );
  }
}

/// Single text input used across login, registration, profile and search.
class EgymtField extends StatelessWidget {
  final TextEditingController? controller;
  final String hint;
  final IconData? icon;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final bool readOnly;
  final bool autofocus;
  final VoidCallback? onTap;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  const EgymtField({
    Key? key,
    this.controller,
    this.hint = '',
    this.icon,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.readOnly = false,
    this.autofocus = false,
    this.onTap,
    this.onChanged,
    this.textInputAction,
    this.onSubmitted,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: egSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: egBorder),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        onSubmitted: onSubmitted,
        readOnly: readOnly,
        autofocus: autofocus,
        onTap: onTap,
        onChanged: onChanged,
        cursorColor: egOrange,
        style: TextStyle(color: egText, fontSize: 16),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: egMuted, fontSize: 15),
          prefixIcon: icon == null ? null : Icon(icon, color: egMuted, size: 20),
          suffixIcon: suffix,
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        ),
      ),
    );
  }
}

/// Primary (filled orange) or outlined button, full width.
class EgymtButton extends StatelessWidget {
  final String label;

  /// Null disables the button.
  final VoidCallback? onTap;
  final IconData? icon;
  final bool outlined;

  /// Shows a spinner instead of the label and ignores taps.
  final bool busy;

  /// Red text, for destructive actions.
  final bool danger;

  const EgymtButton({
    Key? key,
    required this.label,
    required this.onTap,
    this.icon,
    this.outlined = false,
    this.busy = false,
    this.danger = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    final foreground = danger ? egError : (outlined ? egText : Colors.black);
    return Opacity(
      opacity: onTap == null && !busy ? 0.45 : 1,
      child: _buildButton(foreground, enabled),
    );
  }

  Widget _buildButton(Color foreground, bool enabled) {
    return Material(
      color: outlined ? Colors.transparent : egOrange,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: enabled ? onTap : null,
        child: Container(
          height: 52,
          width: double.infinity,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: outlined ? Border.all(color: egBorder) : null,
          ),
          child: busy
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(foreground),
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 20, color: foreground),
                      SizedBox(width: 10),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Circular avatar. Falls back to the default image when the URL is empty.
class EgymtAvatar extends StatefulWidget {
  final String? imageUrl;
  final double size;
  final int? avatarIndex;
  /// Stable user ID: allows the disk cache to reuse the avatar across URL refreshes.
  final String? cacheKey;

  const EgymtAvatar({Key? key, this.imageUrl, this.avatarIndex, this.cacheKey, this.size = 52}) : super(key: key);

  @override
  State<EgymtAvatar> createState() => _EgymtAvatarState();
}

class _EgymtAvatarState extends State<EgymtAvatar> {
  String? _lastUsableUrl;
  File? _cachedAvatarFile;

  @override
  void initState() {
    super.initState();
    _remember(widget.imageUrl);
    _loadDiskCopy();
  }

  @override
  void didUpdateWidget(covariant EgymtAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldKey = oldWidget.cacheKey ?? (oldWidget.imageUrl ?? '').trim();
    final newKey = widget.cacheKey ?? (widget.imageUrl ?? '').trim();
    if (oldKey != newKey) {
      _cachedAvatarFile = null;
      _lastUsableUrl = null;
      _remember(widget.imageUrl);
      _loadDiskCopy();
    } else {
      _remember(widget.imageUrl);
    }
  }

  Future<void> _loadDiskCopy() async {
    final key = widget.cacheKey ?? _lastUsableUrl;
    if (key == null || key.isEmpty) return;
    try {
      final cached = await AvatarDiskCache.instance.getFileFromCache(key);
      if (!mounted || cached == null) return;
      setState(() => _cachedAvatarFile = cached.file);
    } catch (_) {}
  }

  void _remember(String? url) {
    final value = (url ?? '').trim();
    if (value.isNotEmpty) _lastUsableUrl = value;
  }

  @override
  Widget build(BuildContext context) {
    final requestedIndex = widget.avatarIndex;
    final savedIndex = requestedIndex != null &&
            requestedIndex >= 1 &&
            requestedIndex <= 12
        ? requestedIndex
        : null;
    // Avatars are bundled assets only. A saved selection wins; legacy profiles
    // receive a stable local character derived from their UID. Never depend on
    // profileUrl, remote cache, or network availability to render an avatar.
    final localIndex = savedIndex ?? avatarIndexForUserId(widget.cacheKey) ?? 1;
    final avatar = profileWidget(avatarIndex: localIndex);
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: egBorder)),
      child: ClipOval(child: avatar),
    );
  }
}
/// Message shown when a data stream fails, instead of an endless spinner.
Widget loadErrorView(String message) {
  return EgymtEmptyState(icon: Icons.cloud_off, message: message);
}

/// Centered icon and message for empty lists and failures.
class EgymtEmptyState extends StatelessWidget {
  final IconData icon;
  final String message;

  const EgymtEmptyState({Key? key, required this.icon, required this.message})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: egCharcoal,
                shape: BoxShape.circle,
                border: Border.all(color: egBorder),
              ),
              child: Icon(icon, size: 32, color: egMuted),
            ),
            SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: egMuted, fontSize: 14, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }
}

/// Centered orange spinner used while a screen loads.
class EgymtLoading extends StatelessWidget {
  const EgymtLoading({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(egOrange)),
    );
  }
}

/// Small muted section heading. Text is shown as given (Arabic has no letter case).
class EgymtSectionTitle extends StatelessWidget {
  final String text;

  const EgymtSectionTitle(this.text, {Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(start: 4),
      child: Text(
        text,
        style: TextStyle(color: egMuted, fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Raised dark card.
class EgymtCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const EgymtCard({Key? key, required this.child, this.padding = const EdgeInsets.all(16)})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: egCharcoal,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: egBorder),
      ),
      child: child,
    );
  }
}

/// Row with a leading icon, a title, an optional subtitle and a trailing widget.
class EgymtTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const EgymtTile({
    Key? key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: egSurface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: egOrange),
            ),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(color: egText, fontSize: 15, fontWeight: FontWeight.w600)),
                  if (subtitle != null) ...[
                    SizedBox(height: 3),
                    Text(subtitle!,
                        style: TextStyle(color: egMuted, fontSize: 12.5, height: 1.4)),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

/// Offline bundled group emblems. Index 1-8 maps to assets/group_emblems.
/// These are bundled assets, so selected group emblems remain available offline.
class EgymtGroupEmblem extends StatelessWidget {
  final int index;
  final double size;
  final String? imageUrl;
  const EgymtGroupEmblem({Key? key, required this.index, this.size=52, this.imageUrl}) : super(key:key);
  static const paths = [
    'assets/group_emblems/01_wings_of_freedom.png',
    'assets/group_emblems/02_garrison_rose.png',
    'assets/group_emblems/03_military_police_unicorn.png',
    'assets/group_emblems/04_cadet_corps_swords.png',
    'assets/group_emblems/05_the_walls.png',
    'assets/group_emblems/06_odm_gear_blades.png',
    'assets/group_emblems/07_basement_key.png',
    'assets/group_emblems/08_titans_crest.png',
  ];
  @override Widget build(BuildContext context) {
    // A group's chosen photo must take precedence over the default emblem.
    // Keep the bundled emblem as the offline/error fallback.
    final url = (imageUrl ?? '').trim();
    if (url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * .22),
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _localEmblem(),
        ),
      );
    }
    return _localEmblem();
  }

  Widget _localEmblem() {
    if (index >= 1 && index <= paths.length) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * .22),
        child: Image.asset(paths[index - 1], width: size, height: size, fit: BoxFit.cover),
      );
    }
    return EgymtAvatar(size: size);
  }
}
