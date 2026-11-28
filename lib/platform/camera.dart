import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../data/avatar_image.dart';

// Permissão de câmera negada pelo usuário.
class CameraDeniedException implements Exception {
  const CameraDeniedException();
}

// Câmera para a foto de perfil. Devolve a foto já recortada (JPEG 512 x 512)
// ou null se o usuário cancelou. Os testes usam uma câmera falsa.
abstract interface class AvatarCamera {
  // `onCaptured` avisa que a foto foi tirada, antes do recorte, para a tela
  // já mostrar o carregamento.
  Future<Uint8List?> takePhoto({VoidCallback? onCaptured});
}

// Ponto de plataforma: o plugin image_picker abre a câmera do sistema
// (Android: intent da câmera; iOS: UIImagePickerController).
class DeviceCamera implements AvatarCamera {
  final _picker = ImagePicker();

  @override
  Future<Uint8List?> takePhoto({VoidCallback? onCaptured}) async {
    final XFile? file;
    try {
      file = await _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        // Reduzida no aparelho antes do recorte, para não decodificar 12 MP.
        maxWidth: 1080,
        maxHeight: 1080,
      );
    } on PlatformException catch (e) {
      if (e.code == 'camera_access_denied') throw const CameraDeniedException();
      rethrow;
    }
    if (file == null) return null;
    onCaptured?.call();
    final bytes = await file.readAsBytes();
    // Fora da thread da interface: decodificar e recortar leva alguns décimos.
    return compute(squareAvatar, bytes);
  }
}
