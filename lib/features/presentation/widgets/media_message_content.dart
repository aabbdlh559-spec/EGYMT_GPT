import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/data/remote/data_sources/storage_provider.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// Displays media URLs stored in message.content. Legacy Firebase URLs remain
/// supported; Supabase object markers are exchanged for short-lived URLs.
class MediaMessageContent extends StatefulWidget {
  final String type;
  final String url;
  final String channelId;
  final String channelType;
  final Color foreground;
  final Color accent;

  const MediaMessageContent({
    Key? key,
    required this.type,
    required this.url,
    required this.channelId,
    required this.channelType,
    required this.foreground,
    required this.accent,
  }) : super(key: key);

  @override
  State<MediaMessageContent> createState() => _MediaMessageContentState();
}

class _MediaMessageContentState extends State<MediaMessageContent> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _playerSubscription;
  String? _resolvedUrl;
  bool _urlResolving = false;
  bool _urlFailed = false;
  bool _playing = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _playerSubscription = _player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _playing = state == PlayerState.playing;
        if (state == PlayerState.completed || state == PlayerState.stopped) {
          _loading = false;
        }
      });
    });
    unawaited(_resolveMediaUrl());
  }

  @override
  void didUpdateWidget(covariant MediaMessageContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.channelId != widget.channelId ||
        oldWidget.channelType != widget.channelType) {
      unawaited(_player.stop());
      _playing = false;
      _resolvedUrl = null;
      _urlFailed = false;
      unawaited(_resolveMediaUrl());
    }
  }

  Future<void> _resolveMediaUrl() async {
    if (!widget.url.startsWith(StorageProviderRemoteDataSource.mediaPrefix)) {
      if (mounted) setState(() {
        _resolvedUrl = widget.url;
        _urlResolving = false;
        _urlFailed = false;
      });
      return;
    }
    if (mounted) setState(() {
      _urlResolving = true;
      _urlFailed = false;
    });
    try {
      final url = await StorageProviderRemoteDataSource.resolveChatMediaUrl(
        content: widget.url,
        channelId: widget.channelId,
        channelType: widget.channelType,
      );
      if (!mounted) return;
      setState(() {
        _resolvedUrl = url;
        _urlResolving = false;
        _urlFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _urlResolving = false;
        _urlFailed = true;
      });
    }
  }

  Future<void> _toggleAudio() async {
    if (_loading || _resolvedUrl == null) return;
    try {
      if (_playing) {
        await _player.pause();
      } else {
        setState(() => _loading = true);
        await _player.play(UrlSource(_resolvedUrl!));
        if (mounted) setState(() => _loading = false);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.mediaPlaybackFailed(error.toString()))),
        );
      }
    }
  }

  Widget _imageLoading({required double width, required double height}) {
    if (_urlResolving) {
      return SizedBox(
        width: width,
        height: height,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    return SizedBox(
      width: width,
      height: height,
      child: const Center(child: Icon(Icons.broken_image_outlined, size: 34)),
    );
  }

  @override
  void dispose() {
    _playerSubscription?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.type == 'IMAGE') {
      final imageUrl = _resolvedUrl;
      if (imageUrl == null || imageUrl.isEmpty) {
        return _imageLoading(width: 230, height: 150);
      }
      return GestureDetector(
        onTap: () {
          showDialog<void>(
            context: context,
            builder: (dialogContext) => Dialog(
              backgroundColor: Colors.black,
              insetPadding: const EdgeInsets.all(12),
              child: InteractiveViewer(
                child: CachedNetworkImage(
                  imageUrl: imageUrl,
                  fit: BoxFit.contain,
                  placeholder: (_, __) => const SizedBox(
                    height: 180,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  errorWidget: (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Icon(Icons.broken_image_outlined, color: Colors.white, size: 42),
                  ),
                ),
              ),
            ),
          );
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: CachedNetworkImage(
            imageUrl: imageUrl,
            width: 230,
            height: 190,
            fit: BoxFit.cover,
            placeholder: (_, __) => const SizedBox(
              width: 230,
              height: 150,
              child: Center(child: CircularProgressIndicator()),
            ),
            errorWidget: (_, __, ___) => const SizedBox(
              width: 230,
              height: 100,
              child: Center(child: Icon(Icons.broken_image_outlined, size: 34)),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      width: 210,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: _urlResolving || _resolvedUrl == null ? null : _toggleAudio,
            icon: _urlResolving || _loading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: widget.accent),
                  )
                : Icon(_playing ? Icons.pause_circle_filled : Icons.play_circle_fill,
                    color: widget.accent, size: 32),
          ),
          Expanded(
            child: Text(
              _urlFailed ? 'تعذر تحميل الملف، أعد فتح المحادثة' : context.l10n.mediaVoicePreview,
              style: TextStyle(color: widget.foreground, fontSize: 14),
            ),
          ),
          Icon(Icons.graphic_eq, color: widget.accent, size: 20),
        ],
      ),
    );
  }
}
