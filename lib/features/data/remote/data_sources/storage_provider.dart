import 'dart:async';
import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

class StorageProviderRemoteDataSource {
  static FirebaseStorage _storage = FirebaseStorage.instance;
  static const Duration uploadTimeout = Duration(seconds: 90);

  static Future<String> uploadFile({required File file}) async {
    if (!await file.exists()) {
      throw StateError('الملف المحدد غير موجود على الجهاز');
    }
    final length = await file.length();
    if (length == 0) {
      throw StateError('الملف المحدد فارغ');
    }

    final originalName = getNameOnly(file.path);
    final extension = originalName.contains('.')
        ? originalName.split('.').last.toLowerCase()
        : '';
    final contentType = _contentType(extension);
    final safeName = '${DateTime.now().microsecondsSinceEpoch}_${originalName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')}';
    final ref = _storage.ref().child('Documents/$safeName');

    final task = ref.putFile(
      file,
      SettableMetadata(contentType: contentType),
    );

    try {
      final snapshot = await task.timeout(
        uploadTimeout,
        onTimeout: () async {
          await task.cancel();
          throw TimeoutException('انتهت مهلة رفع الملف بعد 90 ثانية');
        },
      );
      return await snapshot.ref.getDownloadURL().timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw TimeoutException('تم رفع الملف لكن تعذر الحصول على رابط التنزيل'),
      );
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
      default:
        return 'application/octet-stream';
    }
  }

  static String getNameOnly(String path) {
    return path.split('/').last.split('%').last.split('?').first;
  }
}
