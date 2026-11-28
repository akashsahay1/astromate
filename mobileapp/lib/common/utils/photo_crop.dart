import 'package:material_ui/material_ui.dart';
import 'package:image_cropper/image_cropper.dart';

import '../design/brand.dart';

/// Native crop screen for profile photos: square frame, pinch to zoom, drag to place.
/// Returns the cropped file path, or null if the user cancelled.
Future<String?> cropProfilePhoto(String path) async {
  final f = await ImageCropper().cropImage(
    sourcePath: path,
    aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
    maxWidth: 800,
    maxHeight: 800,
    compressQuality: 85,
    uiSettings: [
      AndroidUiSettings(
        toolbarTitle: 'Adjust photo',
        toolbarColor: Colors.white,
        toolbarWidgetColor: B.ink,
        statusBarLight: true,
        activeControlsWidgetColor: B.red,
        lockAspectRatio: true,
        hideBottomControls: false,
        initAspectRatio: CropAspectRatioPreset.square,
      ),
      IOSUiSettings(
        title: 'Adjust photo',
        aspectRatioLockEnabled: true,
        resetAspectRatioEnabled: false,
        aspectRatioPickerButtonHidden: true,
        doneButtonTitle: 'Use photo',
      ),
    ],
  );
  return f?.path;
}
