import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// Displays media URLs stored in message.content. Existing TEXT messages keep
/// using their normal text bubble; this widget is only used for IMAGE/AUDIO.
class MediaMessageContent extends StatefulWidget {
  final String type;
  final String url;
  final Color foreground;
  final Color accent;

  const MediaMessageContent({
    Key? key,
    required this.type,
    required this.url,
    required this.foreground,
    required this.accent,
  }) : super(key: key);

  @override
  State<MediaMessageContent> createState() => _MediaMessageContentState();
}

class _MediaMessageContentState extends State<MediaMessageContent> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _playerSubscription;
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
  }

  @override
  void didUpdateWidget(covariant MediaMessageContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _player.stop();
      _playing = false;
    }
  }

  Future<void> _toggleAudio() async {
    if (_loading) return;
    try {
      if (_playing) {
        await _player.pause();
      } else {
        setState(() => _loading = true);
        await _player.play(UrlSource(widget.url));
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

  @override
  void dispose() {
    _playerSubscription?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.type == 'IMAGE') {
      return GestureDetector(
        onTap: () {
          showDialog<void>(
            context: context,
            builder: (dialogContext) => Dialog(
              backgroundColor: Colors.black,
              insetPadding: const EdgeInsets.all(12),
              child: InteractiveViewer(
                child: CachedNetworkImage(
                  imageUrl: widget.url,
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
            imageUrl: widget.url,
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
            onPressed: _toggleAudio,
            icon: _loading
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
              context.l10n.mediaVoicePreview,
              style: TextStyle(color: widget.foreground, fontSize: 14),
            ),
          ),
          Icon(Icons.graphic_eq, color: widget.accent, size: 20),
        ],
      ),
    );
  }
}
