import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import '../crypto/crypto.dart';

class SecureStore {
  SecureStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
                synchronizable: false,
              ),
              wOptions: WindowsOptions(),
            );

  final FlutterSecureStorage _storage;
  static const _identityKey = 'ark8.identity';
  static const _prekeysKey = 'ark8.prekeys';
  static const _dbKey = 'ark8.dbkey';
  static const _lockPinKey = 'ark8.lockpin';
  static const _settingsKey = 'ark8.settings';

  Future<void> writeIdentity(Identity identity) async {
    await _storage.write(key: _identityKey, value: jsonEncode(serializeIdentity(identity)));
  }

  Future<Identity?> readIdentity() async {
    final raw = await _storage.read(key: _identityKey);
    if (raw == null) return null;
    return deserializeIdentity(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> writePreKeys(LocalPreKeys keys) async {
    await _storage.write(key: _prekeysKey, value: jsonEncode(keys.toJson()));
  }

  Future<LocalPreKeys?> readPreKeys() async {
    final raw = await _storage.read(key: _prekeysKey);
    if (raw == null) return null;
    return LocalPreKeys.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<Uint8List> dbKey() async {
    final existing = await _storage.read(key: _dbKey);
    if (existing != null) return b64ToBytes(existing);
    final key = randomBytes(32);
    await _storage.write(key: _dbKey, value: bytesToB64(key));
    return key;
  }

  Future<void> writeLockPin(String pin) => _storage.write(key: _lockPinKey, value: pin);
  Future<String?> readLockPin() => _storage.read(key: _lockPinKey);

  Future<void> writeSettings(Map<String, dynamic> settings) =>
      _storage.write(key: _settingsKey, value: jsonEncode(settings));

  Future<Map<String, dynamic>> readSettings() async {
    final raw = await _storage.read(key: _settingsKey);
    if (raw == null) return {};
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<File> _dbFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/ark8.vault');
  }

  Future<void> writeVault(Map<String, dynamic> vault) async {
    final key = await dbKey();
    final packed = await aeadEncrypt(key, utf8Bytes(jsonEncode(vault)), utf8Bytes('ARK8-Vault'));
    final file = await _dbFile();
    await file.writeAsBytes(packed, flush: true);
    await _excludeFromBackup(file);
  }

  Future<void> _excludeFromBackup(File file) async {
    if (!Platform.isIOS) return;
    try {
      await const MethodChannel('app.ark8.messenger/privacy').invokeMethod(
        'excludeFromBackup',
        {'path': file.path},
      );
    } catch (_) {}
  }

  Future<Map<String, dynamic>> readVault() async {
    final file = await _dbFile();
    if (!await file.exists()) return {};
    await _excludeFromBackup(file);
    final key = await dbKey();
    final packed = await file.readAsBytes();
    final clear = await aeadDecrypt(key, packed, utf8Bytes('ARK8-Vault'));
    return jsonDecode(fromUtf8(clear)) as Map<String, dynamic>;
  }

  Future<void> panicWipe() async {
    await _storage.deleteAll();
    final file = await _dbFile();
    if (await file.exists()) {
      final len = await file.length();
      await file.writeAsBytes(randomBytes(len == 0 ? 64 : len), flush: true);
      await file.delete();
    }
  }
}
