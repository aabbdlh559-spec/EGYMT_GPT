import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:http/http.dart' as http;

class StorageProviderRemoteDataSource {
  static FirebaseStorage _storage = FirebaseStorage.instance;
  static const Duration uploadTimeout = Duration(seconds: 90);

  static const String _supabaseUrl = 'https://fuzlwbctrzzkjxmrbiwl.supabase.co';
  static const String _publishableKey = 'sb_publishable_SpuKT1Mc-Mz9U3F-0m3cyQ_41SiYMBy';
  static const String _functionUrl = '$_supabaseUrl/functions/v1/egymt-media';
  static const String _bucket = 'egymt-media';
  static const String mediaPrefix = 'egymt-supabase-media://';
  static const int _maxBytes = 50 * 1024 * 1024;

  /// Existing Firebase Storage upload, kept for profile avatars until avatar
  /// migration is implemented separately.
  static Future<String> uploadFile({required File file}) async {
    if (!await file.exists()) throw StateError('The selected file does not exist on this device');
    final length = await file.length();
    if (length == 0) throw StateError('The selected file is empty');
    final originalName = getNameOnly(file.path);
    final extension = originalName.contains('.') ? originalName.split('.').last.toLowerCase() : '';
    final contentType = _contentType(extension);
    final safeName = '${DateTime.now().microsecondsSinceEpoch}_${originalName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')}';
    final ref = _storage.ref().child('Documents/$safeName');
    final task = ref.putFile(file, SettableMetadata(contentType: contentType));
    try {
      final snapshot = await task.timeout(
        uploadTimeout,
        onTimeout: () async {
          await task.cancel();
          throw TimeoutException('File upload timed out after 90 seconds');
        },
      );
      return await snapshot.ref.getDownloadURL().timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw TimeoutException('File uploaded but its download URL could not be retrieved'),
      );
    } on FirebaseException {
      rethrow;
    }
  }

  /// Requests a one-time upload URL after Firebase token and channel membership
  /// are checked by the Supabase Edge Function, then streams the file directly
  /// to Storage (the 50MB file does not pass through the Edge Function).
  static Future<String> uploadChatMedia({
    required File file,
    required String channelId,
    required String channelType,
  }) async {
    if (!await file.exists()) throw StateError('The selected file does not exist on this device');
    final size = await file.length();
    if (size <= 0) throw StateError('The selected file is empty');
    if (size > _maxBytes) throw StateError('File size exceeds 50 MB');

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Sign in before sending media');
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) throw StateError('Could not verify your account');

    final fileName = getNameOnly(file.path);
    final extension = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';
    final contentType = _contentType(extension);
    if (!contentType.startsWith('image/') && !contentType.startsWith('audio/')) {
      throw StateError('This file type is not supported for upload');
    }

    final client = http.Client();
    try {
      final createResponse = await client.post(
        Uri.parse(_functionUrl),
        headers: {
          'apikey': _publishableKey,
          'Authorization': 'Bearer $idToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'action': 'createUploadUrl',
          'channelId': channelId,
          'channelType': channelType,
          'fileName': fileName,
          'contentType': contentType,
          'size': size,
        }),
      ).timeout(const Duration(seconds: 30));
      final createBody = jsonDecode(createResponse.body);
      if (createResponse.statusCode < 200 || createResponse.statusCode >= 300) {
        throw StateError('Could not prepare upload URL: ${createBody['error'] ?? createResponse.statusCode}');
      }
      final signedUrl = createBody['signedUrl'] as String?;
      final uploadToken = createBody['token'] as String?;
      final path = createBody['path'] as String?;
      if (signedUrl == null || signedUrl.isEmpty || uploadToken == null || uploadToken.isEmpty || path == null || path.isEmpty) {
        throw StateError('Upload URL response is incomplete');
      }

      // Supabase's signed-upload endpoint requires the token returned by
      // createSignedUploadUrl. Some responses include it in signedUrl already;
      // add it explicitly when missing and normalize relative URLs.
      var uploadUri = Uri.parse(signedUrl);
      if (!uploadUri.hasScheme) {
        final relativePath = signedUrl.startsWith('/') ? signedUrl.substring(1) : signedUrl;
        uploadUri = Uri.parse('$_supabaseUrl/storage/v1/').resolve(relativePath);
      }
      if (!uploadUri.queryParameters.containsKey('token')) {
        uploadUri = uploadUri.replace(queryParameters: {
          ...uploadUri.queryParameters,
          'token': uploadToken,
        });
      }

      final request = http.StreamedRequest('PUT', uploadUri);
      request.headers['apikey'] = _publishableKey;
      request.headers['Content-Type'] = contentType;
      request.headers['x-upsert'] = 'false';
      request.contentLength = size;

      final responseFuture = client.send(request);
      await request.sink.addStream(file.openRead());
      await request.sink.close();
      final response = await responseFuture.timeout(const Duration(minutes: 4));
      final responseBody = await response.stream.bytesToString();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError('Storage upload failed (${response.statusCode}): $responseBody');
      }
      return '$mediaPrefix$path';
    } finally {
      client.close();
    }
  }

  /// Best-effort cleanup for an uploaded media file when Firestore rejects
  /// the corresponding message (for example, because either user blocked).
  static Future<void> deleteChatMedia({
    required String content,
    required String channelId,
    required String channelType,
  }) async {
    if (!content.startsWith(mediaPrefix)) return;
    final path = content.substring(mediaPrefix.length);
    if (path.isEmpty || path.contains('..')) throw StateError('Invalid media path');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Sign in before deleting chat media');
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) throw StateError('Could not verify your account');

    final response = await http.post(
      Uri.parse(_functionUrl),
      headers: {
        'apikey': _publishableKey,
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'action': 'deleteUpload',
        'channelId': channelId,
        'channelType': channelType,
        'path': path,
      }),
    ).timeout(const Duration(seconds: 30));
    final body = jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Could not clean up uploaded media: ${body['error'] ?? response.statusCode}');
    }
  }

  /// Converts the internal storage marker in Firestore into a short-lived URL.
  /// Old Firebase download URLs are returned unchanged.
  static Future<String> resolveChatMediaUrl({
    required String content,
    required String channelId,
    required String channelType,
  }) async {
    if (!content.startsWith(mediaPrefix)) return content;
    final path = content.substring(mediaPrefix.length);
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Sign in to view media');
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) throw StateError('Could not verify your account');

    final response = await http.post(
      Uri.parse(_functionUrl),
      headers: {
        'apikey': _publishableKey,
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'action': 'signedUrl',
        'channelId': channelId,
        'channelType': channelType,
        'path': path,
      }),
    ).timeout(const Duration(seconds: 30));
    final body = jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Could not prepare media viewing URL: ${body['error'] ?? response.statusCode}');
    }
    final signedUrl = body['signedUrl'] as String?;
    if (signedUrl == null || signedUrl.isEmpty) throw StateError('Media viewing URL is missing');
    return signedUrl;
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
