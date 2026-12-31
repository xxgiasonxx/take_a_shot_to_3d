import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

class PhotoPreview extends StatelessWidget {
  const PhotoPreview({
    super.key,
    required this.assetPath,
    this.bytes,
    this.fit = BoxFit.cover,
  });

  final String assetPath;
  final Uint8List? bytes;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (bytes != null) {
      return Image.memory(bytes!, fit: fit);
    }
    return Image.asset(assetPath, fit: fit);
  }
}
