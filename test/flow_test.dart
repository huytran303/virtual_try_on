import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:virtual_try_on/api.dart';
import 'package:virtual_try_on/app_state.dart';
import 'package:virtual_try_on/main.dart';
import 'package:virtual_try_on/screens/catalog.dart';
import 'package:virtual_try_on/screens/confirm.dart';

import 'fake_server.dart';

void main() {
  late FakeServer server;

  Future<void> start(WidgetTester tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    server = FakeServer();
    app = AppState(api: Api(client: server.client, baseUrl: 'http://test'));
    await tester.pumpWidget(const TryOnApp());
    await tester.pumpAndSettle();
  }

  /// Screens with a spinner never "settle"; advance time in steps instead.
  Future<void> wait(WidgetTester tester, [int seconds = 1]) async {
    for (var i = 0; i < seconds * 2; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  Future<void> signIn(WidgetTester tester, {String password = 'password1'}) async {
    await tester.enterText(find.byType(TextField).at(0), 'me@example.com');
    await tester.enterText(find.byType(TextField).at(1), password);
    await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
    await wait(tester);
  }

  /// Catalog → "Chi tiết áo" → "Thử áo này".
  Future<void> choose(WidgetTester tester, String name) async {
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết áo'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Thử áo này'));
    await tester.pumpAndSettle();
  }

  /// Any Material button (plain or .icon variant) that shows [text].
  ButtonStyleButton button(WidgetTester tester, String text) => tester.widget<ButtonStyleButton>(
        find.ancestor(of: find.text(text), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)).first,
      );

  Future<void> signInFromCatalog(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Đăng nhập / Đăng ký'));
    await tester.pumpAndSettle();
    await signIn(tester);
    await tester.pumpAndSettle();
  }

  testWidgets('portrait catalog keeps upload above the grid on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await start(tester);
    final upload = find.text('Chọn trang phục');
    final shirt = find.text('Áo thun trắng basic');
    expect(upload.hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(upload).dy, lessThan(tester.getTopLeft(shirt).dy));
    await tester.ensureVisible(shirt);
    await tester.pumpAndSettle();
    await choose(tester, 'Áo thun trắng basic');
    expect(find.text('Chụp ảnh').hitTestable(), findsOneWidget);
  });

  testWidgets('guest browses, logs in mid-flow, sees the result, then tries another garment with the same photo',
      (tester) async {
    await start(tester);
    expect(find.text('Áo thun trắng basic'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Polo'));
    await tester.pumpAndSettle();
    expect(find.text('Áo thun trắng basic'), findsNothing);

    // Without a photo, choosing a garment leads to the photo step.
    await choose(tester, 'Polo xanh rêu');
    expect(find.text('Chụp ảnh'), findsOneWidget);
    expect(find.text('Chọn từ thư viện'), findsOneWidget);
    expect(app.garment!.id, 7);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    // The camera/gallery picker is a platform plugin; provide its output directly.
    app.setPhoto(tinyPng);
    await tester.pumpAndSettle();
    expect(find.textContaining('Đang dùng ảnh của bạn'), findsOneWidget);
    await choose(tester, 'Polo xanh rêu');
    expect(find.text('Xác nhận thử đồ'), findsOneWidget);
    expect(server.created, isEmpty, reason: 'nothing is sent before the user confirms');

    // Confirming as a guest asks for login, then continues with the same garment and photo.
    await tester.tap(find.text('Thử áo này'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Đăng nhập'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'not-an-email');
    await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Email chưa đúng định dạng'), findsOneWidget);
    expect(find.text('Nhập mật khẩu.'), findsOneWidget);
    await signIn(tester, password: 'wrong-password');
    expect(find.textContaining('Email hoặc mật khẩu chưa đúng'), findsOneWidget);
    await signIn(tester);

    expect(server.created.single['garmentId'], '7');
    expect(find.text('Lên đồ một chút…'), findsOneWidget);
    await wait(tester, 5);
    expect(find.text('Kết quả'), findsOneWidget);
    expect(find.text('So sánh'), findsOneWidget);
    expect(find.text('Lưu ảnh'), findsOneWidget);

    // "Thử áo khác" returns to the catalog and keeps the photo for the next garment.
    await tester.tap(find.text('Thử áo khác'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đang dùng ảnh của bạn'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Tất cả'));
    await tester.pumpAndSettle();
    await choose(tester, 'Áo thun trắng basic');
    await tester.tap(find.text('Thử áo này'));
    await wait(tester);
    expect(server.created.length, 2);
    expect(server.created[1]['garmentId'], '1');
    expect(server.created[1]['key'], isNot(server.created[0]['key']), reason: 'a different garment is a new request');
    await wait(tester, 5);
    expect(find.text('Kết quả'), findsOneWidget);
  });

  testWidgets('outfit picker switches between one reference and separate uploads', (tester) async {
    await start(tester);
    await tester.tap(find.text('Thử đồ của bạn'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn ảnh cả bộ'), findsOneWidget);
    await tester.tap(find.text('Áo và quần ở hai ảnh riêng'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn ảnh áo'), findsOneWidget);
    expect(find.text('Chọn ảnh quần'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).enabled, isFalse);
  });

  testWidgets('separate uploads reach one job, then catalog clears the bottoms', (tester) async {
    await start(tester);
    await signInFromCatalog(tester);
    app.setPhoto(tinyPng);
    app.setGarmentPhoto(tinyPng, scope: TryScope.separates, bottom: tinyPng);
    Navigator.of(tester.element(find.byType(CatalogScreen)))
        .push(MaterialPageRoute(builder: (_) => const ConfirmScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thử đồ'));
    await wait(tester, 6);
    expect(server.created.single['scope'], 'SEPARATES');
    expect(server.created.single['bottom'], 'true');
    expect(find.text('Bộ đồ của bạn'), findsOneWidget);
    await tester.tap(find.text('Thử đồ khác'));
    await tester.pumpAndSettle();
    app.selectGarment(Garment.fromJson(FakeServer.garments.first, 'http://test'));
    expect(app.bottomPhoto, isNull);
    expect(app.scope, TryScope.top);
  });

  testWidgets('own garment photo: sent instead of a catalog garment, labelled "Áo của bạn" through to history',
      (tester) async {
    await start(tester);
    expect(find.text('Thử đồ của bạn'), findsOneWidget);
    await signInFromCatalog(tester);
    // Both pickers are platform plugins; provide their output directly and open the step the upload button leads to.
    app.setPhoto(tinyPng);
    app.selectGarment(Garment.fromJson(FakeServer.garments.first, 'http://test'));
    app.setGarmentPhoto(tinyPng);
    expect(app.garment, isNull, reason: 'the upload replaces the catalog choice');
    Navigator.of(tester.element(find.byType(CatalogScreen)))
        .push(MaterialPageRoute(builder: (_) => const ConfirmScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Áo của bạn'), findsOneWidget);

    await tester.tap(find.text('Thử áo này'));
    await wait(tester);
    expect(server.created.single['garmentId'], 'upload');
    await wait(tester, 5);
    expect(find.text('Kết quả'), findsOneWidget);
    expect(find.text('Áo của bạn'), findsOneWidget);

    await tester.tap(find.text('Thử áo khác'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Lịch sử thử đồ'));
    await wait(tester);
    expect(find.text('Áo của bạn'), findsOneWidget);
  });

  testWidgets('expired session mid-submit: log in again and the same request goes through once', (tester) async {
    await start(tester);
    app.api.token = 'stale';
    app.setPhoto(tinyPng);
    await tester.pumpAndSettle();
    await choose(tester, 'Polo xanh rêu');
    await tester.tap(find.text('Thử áo này'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Phiên đăng nhập đã hết hạn'), findsOneWidget);
    await signIn(tester);
    expect(find.text('Lên đồ một chút…'), findsOneWidget);
    expect(server.created.single['garmentId'], '7');
    expect(server.jobs.length, 1);
    await wait(tester, 5);
  });

  testWidgets('rapid taps create one job; a failed job keeps the inputs and can be retried', (tester) async {
    await start(tester);
    app.api.token = server.validToken;
    server.finalStatus = 'FAILED';
    server.finalError = 'NO_PERSON_DETECTED';
    app.setPhoto(tinyPng);
    await tester.pumpAndSettle();
    await choose(tester, 'Polo xanh rêu');

    await tester.tap(find.text('Thử áo này'));
    await tester.tap(find.text('Thử áo này'), warnIfMissed: false);
    await tester.pump();
    await tester.tap(find.byType(FilledButton).first, warnIfMissed: false);
    await wait(tester, 6);
    expect(server.created.length, 1);

    expect(find.text('Chưa thử được'), findsOneWidget);
    expect(find.textContaining('AI chưa nhận ra người trong ảnh'), findsOneWidget);
    expect(find.text('Đổi ảnh'), findsOneWidget);
    final firstKey = server.created.single['key'];

    // Manual retry: back on the confirmation with both inputs, sending a new request.
    server.finalStatus = 'COMPLETED';
    server.finalError = null;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận thử đồ'), findsOneWidget);
    await tester.tap(find.text('Thử áo này'));
    await wait(tester, 6);
    expect(server.created.length, 2);
    expect(server.created[1]['key'], isNot(firstKey));
    expect(find.text('Kết quả'), findsOneWidget);
  });

  testWidgets('network loss: submit keeps inputs and reuses the key; status polling recovers', (tester) async {
    await start(tester);
    app.api.token = server.validToken;
    app.setPhoto(tinyPng);
    await tester.pumpAndSettle();
    await choose(tester, 'Polo xanh rêu');

    server.offline = true;
    final key = app.attemptKey;
    await tester.tap(find.text('Thử áo này'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Không kết nối được máy chủ'), findsOneWidget);
    expect(find.text('Xác nhận thử đồ'), findsOneWidget);
    expect(app.attemptKey, key);

    server.offline = false;
    await tester.tap(find.text('Thử lại'));
    await wait(tester);
    expect(server.created.single['key'], key);
    expect(find.text('Lên đồ một chút…'), findsOneWidget);

    server.offline = true;
    await wait(tester, 3);
    expect(find.textContaining('Không kết nối được máy chủ'), findsOneWidget);
    server.offline = false;
    await wait(tester, 8);
    expect(find.text('Kết quả'), findsOneWidget);
  });

  testWidgets('garment hidden after selection, then history list, reopen and delete', (tester) async {
    await start(tester);
    app.api.token = server.validToken;
    app.setPhoto(tinyPng);
    await tester.pumpAndSettle();
    await choose(tester, 'Polo xanh rêu');

    server.createError = 'GARMENT_UNAVAILABLE';
    await tester.tap(find.text('Thử áo này'));
    await tester.pumpAndSettle();
    expect(find.textContaining('không còn trong danh mục'), findsOneWidget);
    server.createError = null;
    await tester.tap(find.text('Chọn áo khác'));
    await tester.pumpAndSettle();

    // Start a job and leave the processing screen before it finishes.
    await choose(tester, 'Áo thun trắng basic');
    await tester.tap(find.text('Thử áo này'));
    await wait(tester);
    expect(find.text('Lên đồ một chút…'), findsOneWidget);
    Navigator.of(tester.element(find.text('Lên đồ một chút…'))).popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Lịch sử thử đồ'));
    await wait(tester);
    expect(find.text('Lịch sử thử đồ'), findsOneWidget);
    expect(find.text('Áo thun trắng basic'), findsOneWidget);
    expect(find.text('Đang xử lý'), findsOneWidget);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.delete_outline)).onPressed, isNull);

    // Reopen the running job from history and watch it complete.
    await tester.tap(find.text('Áo thun trắng basic'));
    await wait(tester, 5);
    expect(find.text('Kết quả'), findsOneWidget);
    await tester.pageBack();
    await wait(tester);
    expect(find.text('Hoàn tất'), findsOneWidget);

    await tester.tap(find.byTooltip('Xóa lượt thử'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
    await wait(tester);
    expect(find.text('Bạn chưa có lượt thử nào.'), findsOneWidget);
    expect(server.jobs, isEmpty);
  });

  testWidgets('garment detail shows the text, handles missing fields, and continues the try-on', (tester) async {
    await start(tester);
    await tester.tap(find.text('Polo xanh rêu'));
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết áo'), findsOneWidget);
    expect(find.text('Polo'), findsWidgets);
    expect(find.text('Chưa có mô tả cho mẫu áo này.'), findsOneWidget);
    expect(find.text('Chất liệu: đang cập nhật'), findsOneWidget);
    expect(app.garment, isNull, reason: 'viewing a garment does not select it');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Áo thun trắng basic'));
    await tester.pumpAndSettle();
    expect(find.text('Áo thun trơn cổ tròn, form suông vừa người.'), findsOneWidget);
    expect(find.text('Chất liệu: 100% cotton'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Thử áo này'));
    await tester.pumpAndSettle();
    expect(find.text('Ảnh của bạn'), findsOneWidget);
    expect(app.garment!.id, 1);
    Navigator.of(tester.element(find.text('Ảnh của bạn'))).popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();

    // With a photo already chosen, the detail screen leads straight to the confirmation.
    app.setPhoto(tinyPng);
    await tester.pumpAndSettle();
    await choose(tester, 'Áo thun trắng basic');
    expect(find.text('Xác nhận thử đồ'), findsOneWidget);
  });

  testWidgets('photo guide appears before the first pick only, and stays reachable', (tester) async {
    await start(tester);
    // The image picker is a platform plugin; count calls and return "cancelled".
    var picks = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/image_picker'),
      (call) async {
        picks++;
        return null;
      },
    );
    await choose(tester, 'Polo xanh rêu');

    await tester.tap(find.text('Chụp ảnh'));
    await tester.pumpAndSettle();
    expect(find.text('Hướng dẫn chụp ảnh'), findsOneWidget);
    expect(find.text('Đứng thẳng, nhìn về phía trước'), findsOneWidget);
    expect(find.textContaining('tránh khoanh tay'), findsOneWidget);
    expect(find.textContaining('xóa ảnh gốc ngay khi lượt thử hoàn tất'), findsOneWidget);
    await tester.pageBack(); // leaving without agreeing does not open the camera
    await tester.pumpAndSettle();
    expect(picks, 0);
    expect(app.guideAccepted, isFalse);

    await tester.tap(find.text('Chụp ảnh'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tôi đã hiểu và đồng ý'));
    await tester.pumpAndSettle();
    expect(find.text('Ảnh của bạn'), findsOneWidget);
    expect(picks, 1);

    await tester.tap(find.text('Chọn từ thư viện'));
    await tester.pumpAndSettle();
    expect(find.text('Hướng dẫn chụp ảnh'), findsNothing);
    expect(picks, 2);

    // Remembered across app restarts.
    final next = AppState(api: Api(client: server.client, baseUrl: 'http://test'));
    await next.restore();
    expect(next.guideAccepted, isTrue);

    await tester.tap(find.byTooltip('Hướng dẫn chụp ảnh'));
    await tester.pumpAndSettle();
    expect(find.text('Tôi đã hiểu và đồng ý'), findsOneWidget);
  });

  testWidgets('rate a result, clear it, and filter history by rating', (tester) async {
    await start(tester);
    app.api.token = server.validToken;
    app.setPhoto(tinyPng);
    await tester.pumpAndSettle();
    await choose(tester, 'Polo xanh rêu');
    await tester.tap(find.text('Thử áo này'));
    await wait(tester, 5);
    expect(find.text('Kết quả'), findsOneWidget);

    await tester.tap(find.text('Ổn'));
    await wait(tester);
    expect(server.jobs['job-1']!['rating'], 'OK');
    await tester.tap(find.text('Ổn')); // tapping the chosen answer again clears it
    await wait(tester);
    expect(server.jobs['job-1']!['rating'], isNull);
    await tester.tap(find.text('Không ổn'));
    await wait(tester);
    expect(server.jobs['job-1']!['rating'], 'NOT_OK');

    // A second, unrated try-on.
    await tester.tap(find.text('Thử áo khác'));
    await tester.pumpAndSettle();
    await choose(tester, 'Áo thun trắng basic');
    await tester.tap(find.text('Thử áo này'));
    await wait(tester, 5);
    Navigator.of(tester.element(find.text('Kết quả'))).popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Lịch sử thử đồ'));
    await wait(tester);
    expect(find.text('Polo xanh rêu'), findsOneWidget);
    expect(find.text('Áo thun trắng basic'), findsOneWidget);
    expect(find.byIcon(Icons.thumb_down_outlined), findsOneWidget); // the badge on the rated row

    await tester.tap(find.widgetWithText(ChoiceChip, 'Không ổn'));
    await tester.pumpAndSettle();
    expect(find.text('Polo xanh rêu'), findsOneWidget);
    expect(find.text('Áo thun trắng basic'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Ổn'));
    await tester.pumpAndSettle();
    expect(find.text('Không có lượt thử nào được đánh giá như vậy.'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Tất cả'));
    await tester.pumpAndSettle();
    expect(find.text('Áo thun trắng basic'), findsOneWidget);
  });

  testWidgets('change password from the account screen', (tester) async {
    await start(tester);
    await signInFromCatalog(tester);
    await tester.tap(find.byTooltip('Tài khoản'));
    await tester.pumpAndSettle();
    expect(find.text('me@example.com'), findsOneWidget);
    await tester.tap(find.text('Đổi mật khẩu'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'wrong-password');
    await tester.enterText(find.byType(TextField).at(1), 'short');
    await tester.tap(find.widgetWithText(FilledButton, 'Đổi mật khẩu'));
    await tester.pumpAndSettle();
    expect(find.text('Mật khẩu cần ít nhất 8 ký tự.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(1), 'newpass12');
    await tester.tap(find.widgetWithText(FilledButton, 'Đổi mật khẩu'));
    await wait(tester);
    expect(find.textContaining('Mật khẩu hiện tại chưa đúng'), findsOneWidget);
    expect(server.password, 'password1');

    await tester.enterText(find.byType(TextField).at(0), 'password1');
    await tester.tap(find.widgetWithText(FilledButton, 'Đổi mật khẩu'));
    await wait(tester);
    expect(server.password, 'newpass12');
    expect(find.textContaining('Đã đổi mật khẩu'), findsOneWidget);
    expect(find.text('Tài khoản'), findsOneWidget);
    expect(app.loggedIn, isTrue, reason: 'this device stays signed in');
  });

  testWidgets('delete account asks for confirmation and the password, then signs out', (tester) async {
    await start(tester);
    await signInFromCatalog(tester);
    await tester.tap(find.byTooltip('Tài khoản'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Xóa tài khoản'));
    await tester.pumpAndSettle();
    expect(find.text('Xóa tài khoản?'), findsOneWidget);
    await tester.tap(find.text('Giữ tài khoản'));
    await tester.pumpAndSettle();
    expect(server.accountDeleted, isFalse);

    await tester.tap(find.text('Xóa tài khoản'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'wrong-password');
    await tester.tap(find.text('Xóa vĩnh viễn'));
    await wait(tester);
    expect(find.textContaining('Mật khẩu hiện tại chưa đúng'), findsOneWidget);
    expect(server.accountDeleted, isFalse);
    expect(app.loggedIn, isTrue);

    await tester.tap(find.text('Xóa tài khoản'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'password1');
    await tester.tap(find.text('Xóa vĩnh viễn'));
    await wait(tester);
    expect(server.accountDeleted, isTrue);
    expect(app.loggedIn, isFalse);
    expect(await const FlutterSecureStorage().read(key: 'token'), isNull);
    expect(find.text('Mặc Ổn Không?'), findsOneWidget);
    expect(find.textContaining('Đã xóa tài khoản'), findsOneWidget);
    expect(find.byTooltip('Đăng nhập / Đăng ký'), findsOneWidget);
  });

  testWidgets('compare is offered only while the original photo is in memory', (tester) async {
    await start(tester);
    app.api.token = server.validToken;
    app.setPhoto(tinyPng);
    await tester.pumpAndSettle();
    await choose(tester, 'Polo xanh rêu');
    await tester.tap(find.text('Thử áo này'));
    await wait(tester, 5);
    expect(find.text('Kết quả'), findsOneWidget);
    expect(button(tester, 'So sánh').onPressed, isNotNull);
    expect(find.textContaining('Không còn ảnh gốc'), findsNothing);

    await tester.tap(find.text('So sánh'));
    await tester.pumpAndSettle();
    expect(find.text('Trước'), findsOneWidget);
    expect(find.text('Sau'), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(find.byType(Slider)).value, lessThan(0.5));
    await tester.pageBack();
    await tester.pumpAndSettle();

    // After an app restart the original is gone (the server deleted it when the job finished).
    Navigator.of(tester.element(find.text('Kết quả'))).popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    app.originals.clear();
    await tester.tap(find.byTooltip('Lịch sử thử đồ'));
    await wait(tester);
    await tester.tap(find.text('Polo xanh rêu'));
    await wait(tester, 2);
    expect(find.text('Kết quả'), findsOneWidget);
    expect(button(tester, 'So sánh').onPressed, isNull);
    expect(find.textContaining('Không còn ảnh gốc'), findsOneWidget);
  });
}
