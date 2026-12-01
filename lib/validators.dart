import 'dart:typed_data';
import 'dart:ui' as ui;

// Keep these limits in sync with backend/src/main/resources/application.properties and AuthController.
const passwordMin = 8;
const passwordMax = 128;
const emailMax = 254;
const maxUploadBytes = 10 * 1024 * 1024;
const minImageSide = 256;
const maxImageSide = 6000;

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Each validator returns an error code (see messages in common.dart) or null when the value is fine.
String? validateEmail(String value) {
  final email = value.trim();
  if (email.isEmpty) return 'EMAIL_REQUIRED';
  if (email.length > emailMax || !_email.hasMatch(email)) {
    return 'EMAIL_INVALID';
  }
  return null;
}

String? validatePassword(String value, {required bool register}) {
  if (value.isEmpty) return 'PASSWORD_REQUIRED';
  if (!register) {
    return null; // on login only the server knows whether it is right
  }
  if (value.length < passwordMin) return 'PASSWORD_TOO_SHORT';
  if (value.length > passwordMax) return 'PASSWORD_TOO_LONG';
  return null;
}

/// Checks size and real file type from the leading bytes; the file name is not trusted.
String? validatePhotoBytes(Uint8List bytes, {int maxBytes = maxUploadBytes}) {
  if (bytes.isEmpty) return 'IMAGE_EMPTY';
  if (bytes.length > maxBytes) return 'IMAGE_TOO_LARGE';
  final jpeg =
      bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF;
  final png =
      bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47;
  if (jpeg || png) return null;
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(4, 8)) == 'ftyp') {
    const heif = {
      'heic',
      'heix',
      'hevc',
      'hevx',
      'heim',
      'heis',
      'mif1',
      'msf1',
    };
    if (heif.contains(String.fromCharCodes(bytes.sublist(8, 12)))) {
      return 'HEIC_NOT_SUPPORTED';
    }
  }
  return 'IMAGE_FORMAT_UNSUPPORTED';
}

String? validateDimensions(int width, int height) {
  if (width < minImageSide || height < minImageSide) return 'IMAGE_TOO_SMALL';
  if (width > maxImageSide || height > maxImageSide) {
    return 'IMAGE_DIMENSIONS_TOO_LARGE';
  }
  return null;
}

/// Full client-side check before upload. Reads only the image header, so large photos stay cheap.
Future<String?> validatePhoto(Uint8List bytes) async {
  final error = validatePhotoBytes(bytes);
  if (error != null) return error;
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final result = validateDimensions(descriptor.width, descriptor.height);
    descriptor.dispose();
    buffer.dispose();
    return result;
  } catch (_) {
    return 'IMAGE_CORRUPT';
  }
}
