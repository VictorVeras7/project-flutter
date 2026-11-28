import 'dart:typed_data';

import 'package:image/image.dart' as img;

// Lado da foto de perfil enviada ao servidor, o mesmo do protótipo.
const avatarSize = 512;

// Foto da câmera -> quadrado central de 512 px em JPEG. A rotação gravada no
// EXIF é aplicada antes do recorte, senão a foto pode sair deitada.
// Devolve null se os bytes não forem uma imagem.
Uint8List? squareAvatar(Uint8List photo) {
  final decoded = img.decodeImage(photo);
  if (decoded == null) return null;
  final upright = img.bakeOrientation(decoded);
  final square = img.copyResizeCropSquare(
    upright,
    size: avatarSize,
    interpolation: img.Interpolation.average,
  );
  return img.encodeJpg(square, quality: 85);
}
