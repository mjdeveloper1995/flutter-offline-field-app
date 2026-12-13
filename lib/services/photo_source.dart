import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

abstract class PhotoSource {
  Future<Uint8List?> take();
}

/// Camera photo, resized and re-compressed on the device so uploads stay
/// small on a weak connection.
class CameraPhotoSource implements PhotoSource {
  final _picker = ImagePicker();

  @override
  Future<Uint8List?> take() async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1600,
      imageQuality: 70,
    );
    return file?.readAsBytes();
  }
}
