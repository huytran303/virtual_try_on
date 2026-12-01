import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:virtual_try_on/common.dart';
import 'package:virtual_try_on/validators.dart';

void main() {
  test('email format', () {
    expect(validateEmail(''), 'EMAIL_REQUIRED');
    expect(validateEmail('   '), 'EMAIL_REQUIRED');
    for (final bad in ['abc', 'a@b', '@b.com', 'a b@c.com', 'a@@b.com']) {
      expect(validateEmail(bad), 'EMAIL_INVALID', reason: bad);
    }
    expect(validateEmail('  Ten@Example.com '), isNull);
    final local = 'a' * (emailMax - '@example.com'.length);
    expect(validateEmail('$local@example.com'), isNull); // exactly 254
    expect(validateEmail('a$local@example.com'), 'EMAIL_INVALID'); // 255
  });

  test('password length boundaries apply to registration only', () {
    expect(validatePassword('', register: true), 'PASSWORD_REQUIRED');
    expect(validatePassword('p' * 7, register: true), 'PASSWORD_TOO_SHORT');
    expect(validatePassword('p' * 8, register: true), isNull);
    expect(validatePassword('p' * 9, register: true), isNull);
    expect(validatePassword('p' * 127, register: true), isNull);
    expect(validatePassword('p' * 128, register: true), isNull);
    expect(validatePassword('p' * 129, register: true), 'PASSWORD_TOO_LONG');
    expect(validatePassword('p', register: false), isNull);
    expect(validatePassword('', register: false), 'PASSWORD_REQUIRED');
  });

  test('photo bytes: size boundary and real file type', () {
    Uint8List jpeg(int length) => Uint8List(length)..setAll(0, [0xFF, 0xD8, 0xFF]);
    expect(validatePhotoBytes(Uint8List(0)), 'IMAGE_EMPTY');
    expect(validatePhotoBytes(jpeg(99), maxBytes: 100), isNull);
    expect(validatePhotoBytes(jpeg(100), maxBytes: 100), isNull);
    expect(validatePhotoBytes(jpeg(101), maxBytes: 100), 'IMAGE_TOO_LARGE');
    expect(validatePhotoBytes(jpeg(maxUploadBytes)), isNull);
    expect(validatePhotoBytes(jpeg(maxUploadBytes + 1)), 'IMAGE_TOO_LARGE');

    final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0]);
    expect(validatePhotoBytes(png), isNull);
    final heic = Uint8List.fromList([0, 0, 0, 24, ...'ftypheic'.codeUnits, 0, 0, 0, 0]);
    expect(validatePhotoBytes(heic), 'HEIC_NOT_SUPPORTED');
    // A text file renamed to .jpg is judged by its content.
    expect(validatePhotoBytes(Uint8List.fromList('not an image'.codeUnits)), 'IMAGE_FORMAT_UNSUPPORTED');
  });

  test('photo dimension boundaries', () {
    expect(validateDimensions(255, 400), 'IMAGE_TOO_SMALL');
    expect(validateDimensions(400, 255), 'IMAGE_TOO_SMALL');
    expect(validateDimensions(256, 256), isNull);
    expect(validateDimensions(257, 400), isNull);
    expect(validateDimensions(5999, 300), isNull);
    expect(validateDimensions(6000, 6000), isNull);
    expect(validateDimensions(6001, 300), 'IMAGE_DIMENSIONS_TOO_LARGE');
    expect(validateDimensions(300, 6001), 'IMAGE_DIMENSIONS_TOO_LARGE');
  });

  test('every backend error code has its own Vietnamese message', () {
    final fallback = errorMessage('SOMETHING_NEW');
    const codes = [
      'NETWORK', 'SERVER_ERROR', 'INTERNAL_ERROR', 'UNAUTHENTICATED', 'EMAIL_INVALID', 'EMAIL_TAKEN',
      'PASSWORD_TOO_SHORT', 'PASSWORD_TOO_LONG', 'INVALID_CREDENTIALS', 'VALIDATION_FAILED', 'REQUEST_INVALID',
      'IMAGE_REQUIRED', 'IMAGE_EMPTY', 'IMAGE_CORRUPT', 'IMAGE_FORMAT_UNSUPPORTED', 'HEIC_NOT_SUPPORTED',
      'IMAGE_TOO_LARGE', 'IMAGE_TOO_SMALL', 'IMAGE_DIMENSIONS_TOO_LARGE', 'GARMENT_REQUIRED', 'GARMENT_NOT_FOUND',
      'GARMENT_UNAVAILABLE', 'GARMENT_IMAGE_MISSING', 'IDEMPOTENCY_KEY_REUSED', 'IDEMPOTENCY_KEY_REQUIRED',
      'JOB_CREATE_FAILED', 'JOB_NOT_FOUND', 'JOB_NOT_FINISHED', 'RESULT_NOT_AVAILABLE', 'NO_PERSON_DETECTED',
      'IMAGE_REJECTED', 'CONTENT_REJECTED', 'PROVIDER_OUT_OF_CREDITS', 'PROVIDER_BUSY', 'PROVIDER_TIMEOUT',
      'PROVIDER_UNCERTAIN', 'INTERRUPTED', 'CURRENT_PASSWORD_WRONG', 'JOB_NOT_COMPLETED', 'RATING_INVALID',
    ];
    for (final code in codes) {
      expect(errorMessage(code), isNot(fallback), reason: code);
    }
  });
}
