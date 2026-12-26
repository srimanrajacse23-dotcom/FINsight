import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../../finance/domain/planning.dart';

/// Check dimensions before decoding. Encoded ImageDescriptor dimensions
/// are unavailable on Flutter web. Only PNG and JPEG are accepted.
bool validImageHeader(Uint8List bytes) {
  if (bytes.length < 24 || bytes.length > Policy.maxBytes) return false;
  final data = ByteData.sublistView(bytes);
  bool fits(int width, int height) =>
      width > 0 && height > 0 && width <= 16000000 ~/ height;
  if (data.getUint32(0) == 0x89504e47 &&
      data.getUint32(4) == 0x0d0a1a0a &&
      data.getUint32(8) == 13 &&
      data.getUint32(12) == 0x49484452) {
    return fits(data.getUint32(16), data.getUint32(20));
  }
  if (data.getUint16(0) != 0xffd8) return false;
  var i = 2;
  while (i + 4 <= bytes.length) {
    if (bytes[i++] != 0xff) return false;
    while (i < bytes.length && bytes[i] == 0xff) {
      i++;
    }
    if (i + 3 > bytes.length) return false;
    final marker = bytes[i++];
    final size = data.getUint16(i);
    if (size < 2 ||
        i + size > bytes.length ||
        marker == 0xda ||
        marker == 0xd9) {
      return false;
    }
    if (marker == 0xc0 || marker == 0xc1 || marker == 0xc2) {
      return size >= 8 && fits(data.getUint16(i + 5), data.getUint16(i + 3));
    }
    i += size;
  }
  return false;
}

Future<void> validatePolicyImage(Uint8List bytes) async {
  if (!validImageHeader(bytes)) throw const FormatException();
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    if (codec.frameCount != 1) throw const FormatException();
    final frame = await codec.getNextFrame();
    try {
      if (frame.image.width * frame.image.height > 16000000) {
        throw const FormatException();
      }
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
