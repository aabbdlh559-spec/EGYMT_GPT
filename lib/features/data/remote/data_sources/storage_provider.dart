import 'dart:async';
import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

/// Firebase Storage remains the single upload path for profile and chat media.
/// Keep media under Documents/ because the deployed Storage rules protect this
/// path and existing message documents store ordinary Firebase download URLs.
class StorageProviderRemoteDataSource {
  static final FirebaseStorage _storage = FirebaseStorage.instance;
  static const Duration _uploadTimeout = Duration(seconds: 90);
  static const int _maxBytes = 12 * 1024 * 1024;

  static Future<String> uploadFile({required File file}) async {
    if (!await file.exists()) {
      throw StateError('The selected file does not exist on this device');
    }

    final size = await file.length();
    if (size <= 0) throw StateError('The selected file is empty');
    if (size > _maxBytes) {
      throw StateError('File size exceeds the 12 MB upload limit');
    }

    final originalName = getNameOnly(file.path);
    final extension = originalName.contains('.')
        ? originalName.split('.').last.toLowerCase()
        : '';
    final contentType = _contentType(extension);
    final safeName = originalName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final objectName = '${DateTime.now().microsecondsSinceEpoch}_$safeName';
    final ref = _storage.ref().child('Documents/$objectName');

    final task = ref.putFile(
      file,
      SettableMetadata(contentType: contentType),
    );

    try {
      final snapshot = await task.timeout(
        _uploadTimeout,
        onTimeout: () async {
          await task.cancel();
          throw TimeoutException('File upload timed out after 90 seconds');
        },
      );
      final url = await snapshot.ref.getDownloadURL().timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw TimeoutException(
          'File uploaded but its download URL could not be retrieved',
        ),
      );
      if (url.isEmpty) throw StateError('Firebase returned an empty download URL');
      return url;
    } on FirebaseException {
      rethrow;
    }
  }

  static String _contentType(String extension) {
    switch (extension) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'm4a':
        return 'audio/mp4';
      case 'aac':
        return 'audio/aac';
      case 'mp3':
        return 'audio/mpeg';
      case 'wav':
        return 'audio/wav';
      case 'ogg':
        return 'audio/ogg';
      case 'webm':
        return 'audio/webm';
      default:
        return 'application/octet-stream';
    }
  }

  static String getNameOnly(String path) {
    return path.split('/').last.split('%').last.split('?').first;
  }
}
