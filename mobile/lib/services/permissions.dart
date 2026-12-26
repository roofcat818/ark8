import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../l10n/ark8_l10n.dart';
import '../theme.dart';

class PermissionsService {
  Future<bool> ensureCamera(BuildContext context) =>
      _ensure(context, Permission.camera, 'permissionCamera');

  Future<bool> ensureMicrophone(BuildContext context) =>
      _ensure(context, Permission.microphone, 'permissionMic');

  Future<bool> ensurePhotos(BuildContext context) =>
      _ensure(context, Permission.photos, 'permissionPhotos');

  Future<bool> ensureCall(BuildContext context, {required bool video}) async {
    final mic = await ensureMicrophone(context);
    if (!mic) return false;
    if (!video) return true;
    if (!context.mounted) return false;
    return ensureCamera(context);
  }

  Future<bool> _ensure(BuildContext context, Permission permission, String reasonKey) async {
    var status = await permission.status;
    if (status.isGranted || status.isLimited) return true;
    status = await permission.request();
    if (status.isGranted || status.isLimited) return true;
    if (!context.mounted) return false;
    await _showDenied(context, reasonKey, permanently: status.isPermanentlyDenied || status.isRestricted);
    return false;
  }

  Future<void> _showDenied(BuildContext context, String reasonKey, {required bool permanently}) async {
    final l10n = Ark8L10n.of(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Ark8Theme.surface,
        title: Text(l10n.t('permissionNeeded')),
        content: Text(l10n.t(reasonKey)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.t('cancel'))),
          if (permanently)
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await openAppSettings();
              },
              child: Text(l10n.t('openSettings')),
            ),
        ],
      ),
    );
  }
}
