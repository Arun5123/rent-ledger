import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';

class OfflineAttachmentStore {
  OfflineAttachmentStore({
    required this.userId,
    SharedPreferences? preferences,
  }) : _preferences = preferences == null
            ? SharedPreferences.getInstance()
            : Future<SharedPreferences>.value(preferences);

  static const _keyPrefix = 'offline_attachments';

  final String? userId;
  final Future<SharedPreferences> _preferences;
  Future<void> _writeLock = Future<void>.value();

  String get _key =>
      '$_keyPrefix:${userId == null || userId!.isEmpty ? 'anonymous' : userId}';

  Future<OfflineAttachment> save({
    required String id,
    required String path,
    required Uint8List bytes,
    String contentType = 'application/octet-stream',
  }) async {
    final attachment = OfflineAttachment(
      id: id,
      path: path,
      contentType: contentType,
      compressedBytes: base64Encode(gzip.encode(bytes)),
      createdAt: DateTime.now().toUtc(),
    );
    await _synchronized(() async {
      final attachments = await _read();
      attachments.removeWhere((item) => item.id == id);
      attachments.add(attachment);
      await _save(attachments);
    });
    return attachment;
  }

  Future<List<OfflineAttachment>> get pending async =>
      (await _read()).where((item) => !item.isUploaded).toList(growable: false);

  Future<Uint8List?> readBytes(String id) async {
    final attachment = (await _read()).cast<OfflineAttachment?>().firstWhere(
          (item) => item?.id == id,
          orElse: () => null,
        );
    if (attachment == null) return null;
    return Uint8List.fromList(
        gzip.decode(base64Decode(attachment.compressedBytes)));
  }

  Future<void> markAttempt(String id, {String? error}) async {
    await _update(
        id,
        (attachment) => attachment.copyWith(
              attempts: attachment.attempts + 1,
              lastError: error,
              status: error == null
                  ? OfflineAttachmentStatus.pending
                  : OfflineAttachmentStatus.failed,
              clearLastError: error == null,
            ));
  }

  Future<void> markUploaded(String id, String url) async {
    await _update(
        id,
        (attachment) => attachment.copyWith(
              status: OfflineAttachmentStatus.uploaded,
              uploadedUrl: url,
              clearLastError: true,
            ));
  }

  Future<void> remove(String id) async {
    await _synchronized(() async {
      final attachments = await _read();
      attachments.removeWhere((item) => item.id == id);
      await _save(attachments);
    });
  }

  Future<List<OfflineAttachment>> _read() async {
    final raw = (await _preferences).getString(_key);
    if (raw == null || raw.isEmpty) return <OfflineAttachment>[];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return <OfflineAttachment>[];
    return decoded.whereType<Map>().map((item) {
      return OfflineAttachment.fromJson(Map<String, dynamic>.from(item));
    }).toList(growable: true);
  }

  Future<void> _update(
    String id,
    OfflineAttachment Function(OfflineAttachment) update,
  ) async {
    await _synchronized(() async {
      final attachments = await _read();
      final index = attachments.indexWhere((item) => item.id == id);
      if (index == -1) return;
      attachments[index] = update(attachments[index]);
      await _save(attachments);
    });
  }

  Future<void> _save(List<OfflineAttachment> attachments) async {
    final preferences = await _preferences;
    if (attachments.isEmpty) {
      await preferences.remove(_key);
    } else {
      await preferences.setString(
        _key,
        jsonEncode(attachments.map((item) => item.toJson()).toList()),
      );
    }
  }

  Future<void> _synchronized(Future<void> Function() action) {
    final next = _writeLock.then((_) => action());
    _writeLock = next.catchError((Object _) {});
    return next;
  }
}

enum OfflineAttachmentStatus { pending, failed, uploaded }

class OfflineAttachment {
  const OfflineAttachment({
    required this.id,
    required this.path,
    required this.contentType,
    required this.compressedBytes,
    required this.createdAt,
    this.status = OfflineAttachmentStatus.pending,
    this.attempts = 0,
    this.lastError,
    this.uploadedUrl,
  });

  final String id;
  final String path;
  final String contentType;
  final String compressedBytes;
  final DateTime createdAt;
  final OfflineAttachmentStatus status;
  final int attempts;
  final String? lastError;
  final String? uploadedUrl;

  bool get isUploaded => status == OfflineAttachmentStatus.uploaded;

  OfflineAttachment copyWith({
    OfflineAttachmentStatus? status,
    int? attempts,
    String? lastError,
    String? uploadedUrl,
    bool clearLastError = false,
  }) =>
      OfflineAttachment(
        id: id,
        path: path,
        contentType: contentType,
        compressedBytes: compressedBytes,
        createdAt: createdAt,
        status: status ?? this.status,
        attempts: attempts ?? this.attempts,
        lastError: clearLastError ? null : lastError ?? this.lastError,
        uploadedUrl: uploadedUrl ?? this.uploadedUrl,
      );

  factory OfflineAttachment.fromJson(Map<String, dynamic> json) =>
      OfflineAttachment(
        id: json['id'] as String,
        path: json['path'] as String,
        contentType: json['contentType'] as String,
        compressedBytes: json['compressedBytes'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        status: OfflineAttachmentStatus.values.byName(
          json['status'] as String? ?? OfflineAttachmentStatus.pending.name,
        ),
        attempts: json['attempts'] as int? ?? 0,
        lastError: json['lastError'] as String?,
        uploadedUrl: json['uploadedUrl'] as String?,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'path': path,
        'contentType': contentType,
        'compressedBytes': compressedBytes,
        'createdAt': createdAt.toIso8601String(),
        'status': status.name,
        'attempts': attempts,
        if (lastError != null) 'lastError': lastError,
        if (uploadedUrl != null) 'uploadedUrl': uploadedUrl,
      };
}
