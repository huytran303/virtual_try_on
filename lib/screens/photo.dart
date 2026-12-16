import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../app_state.dart';
import '../common.dart';
import '../theme.dart';
import '../validators.dart';
import 'confirm.dart';

class PhotoScreen extends StatefulWidget {
  /// [photoOnly] is used when changing the photo from the catalog: saving returns there instead of moving on.
  const PhotoScreen({super.key, this.photoOnly = false});

  final bool photoOnly;

  @override
  State<PhotoScreen> createState() => _PhotoScreenState();
}

class _PhotoScreenState extends State<PhotoScreen> {
  bool _picking = false;
  String? _error;

  Future<void> _pick(ImageSource source) async {
    if (_picking) return;
    if (!app.guideAccepted) {
      final agreed = await _openGuide();
      if (agreed != true || !mounted) return;
    }
    setState(() {
      _picking = true;
      _error = null;
    });
    String? error;
    try {
      // Resizing makes the picker re-encode to JPEG, which also converts HEIC photos from iPhones.
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 90,
      );
      if (file != null) {
        final bytes = await file.readAsBytes();
        error = await validatePhoto(bytes);
        if (error == null) app.setPhoto(bytes);
      } // null: the user cancelled, keep whatever was there
    } on PlatformException catch (e) {
      error = switch (e.code) {
        'camera_access_denied' ||
        'camera_access_denied_without_prompt' ||
        'camera_access_restricted' => 'CAMERA_DENIED',
        'photo_access_denied' => 'PHOTOS_DENIED',
        'no_available_camera' => 'CAMERA_UNAVAILABLE',
        _ => 'PICKER_FAILED',
      };
    } catch (_) {
      error = 'PICKER_FAILED';
    }
    if (mounted) {
      setState(() {
        _picking = false;
        _error = error;
      });
    }
  }

  Future<bool?> _openGuide() =>
      Navigator.of(context)
          .push<bool>(MaterialPageRoute(builder: (_) => const GuideScreen()));

  void _continue() {
    if (widget.photoOnly) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const ConfirmScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final photo = app.photo;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ảnh của bạn'),
        actions: [
          IconButton(
            tooltip: 'Hướng dẫn chụp ảnh',
            icon: const Icon(Icons.help_outline),
            onPressed: _openGuide,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: PhotoFrame(
                  radius: 10,
                  child: photo != null
                      ? Image.memory(
                          photo,
                          fit: BoxFit.contain,
                          semanticLabel: 'Ảnh bạn đã chọn',
                        )
                      : Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                if (app.needsFullBody)
                                  const Icon(
                                    Icons.accessibility_new,
                                    size: 112,
                                    color: accent,
                                  )
                                else
                                  CustomPaint(
                                    size: const Size(144, 164),
                                    painter: const _PoseGuide(accent),
                                  ),
                                const SizedBox(height: 24),
                                Text(
                                  app.needsFullBody
                                      ? 'Chọn ảnh từ đầu đến chân'
                                      : 'Chọn ảnh từ đầu đến hông',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Đứng thẳng, thả hai tay dọc thân người.\nChọn ảnh đủ sáng và chỉ có mình bạn.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    height: 1.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              if (_error != null) ...[
                ErrorNote(_error!),
                const SizedBox(height: 12),
              ],
              if (photo != null && _error == null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Nếu bạn khoanh tay, AI có thể vẽ sai cánh tay. '
                    'Ảnh thả tay hai bên sẽ dễ thử đồ hơn.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              if (photo != null) ...[
                FilledButton(
                  onPressed: _picking ? null : _continue,
                  child: Text(widget.photoOnly ? 'Dùng ảnh này' : 'Tiếp tục'),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: _pickButton(
                      Icons.photo_camera_outlined,
                      photo == null ? 'Chụp ảnh' : 'Chụp lại',
                      ImageSource.camera,
                      photo == null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _pickButton(
                      Icons.photo_library_outlined,
                      photo == null ? 'Chọn từ thư viện' : 'Chọn ảnh khác',
                      ImageSource.gallery,
                      false,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pickButton(
    IconData icon,
    String label,
    ImageSource source,
    bool primary,
  ) {
    final onPressed = _picking ? null : () => _pick(source);
    final child = FittedBox(
      child: Row(
        children: [Icon(icon, size: 20), const SizedBox(width: 8), Text(label)],
      ),
    );
    return primary
        ? FilledButton(onPressed: onPressed, child: child)
        : OutlinedButton(onPressed: onPressed, child: child);
  }
}

class _Tip extends StatelessWidget {
  const _Tip(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

/// Shown before the first photo is taken or chosen; reachable again from the photo screen.
/// The notice must stay in line with "Image retention" in README.md.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Hướng dẫn chụp ảnh')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  children: [
                    Text(
                      'Để AI cho kết quả đẹp',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    const _Tip(
                      Icons.accessibility_new,
                      'Đứng thẳng, nhìn về phía trước',
                    ),
                    const _Tip(
                      Icons.pan_tool_outlined,
                      'Thả tay hai bên, tránh khoanh tay trước ngực',
                    ),
                    const _Tip(
                      Icons.wb_sunny_outlined,
                      'Đủ sáng, không bị ngược sáng',
                    ),
                    _Tip(
                      Icons.crop_portrait,
                      app.needsFullBody
                          ? 'Thấy rõ toàn thân từ đầu đến chân'
                          : 'Thấy rõ thân trên, từ đầu đến hông',
                    ),
                    const _Tip(Icons.person_outline, 'Chỉ một người trong ảnh'),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.shield_outlined, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Ảnh của bạn được xử lý thế nào',
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            style: theme.textTheme.bodySmall?.copyWith(
                              height: 1.6,
                            ),
                            '${const bool.fromEnvironment("QUICK_TUNNEL") ? "• Ảnh đi qua Cloudflare tới máy chủ của ứng dụng và được gửi đến FASHN để tạo ảnh thử đồ." : "• Ảnh được gửi lên máy chủ của ứng dụng và dịch vụ AI chỉ để tạo ảnh thử đồ."}\n'
                            '• Máy chủ xóa ảnh gốc ngay khi lượt thử hoàn tất hoặc thất bại, chậm nhất sau 1 giờ.\n'
                            '• Ảnh kết quả và ảnh trang phục bạn tải lên được lưu trong Lịch sử đến khi bạn xóa lượt thử hoặc xóa tài khoản.\n'
                            '• Ảnh gốc chỉ được giữ trên điện thoại trong lúc mở ứng dụng, để bạn so sánh trước và sau.',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () async {
                  await app.acceptGuide();
                  if (context.mounted) Navigator.of(context).pop(true);
                },
                child: const Text('Tôi đã hiểu và đồng ý'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PoseGuide extends CustomPainter {
  const _PoseGuide(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    for (final x in [0.0, size.width]) {
      for (final y in [0.0, size.height]) {
        canvas.drawPath(
          Path()
            ..moveTo(x == 0 ? 20 : x - 20, y)
            ..lineTo(x, y)
            ..lineTo(x, y == 0 ? 20 : y - 20),
          line,
        );
      }
    }
    final pose = Path()
      ..moveTo(20, 150)
      ..lineTo(26, 87)
      ..quadraticBezierTo(27, 74, 41, 69)
      ..lineTo(61, 62)
      ..lineTo(61, 54)
      ..cubicTo(47, 40, 51, 14, 72, 14)
      ..cubicTo(93, 14, 97, 40, 83, 54)
      ..lineTo(83, 62)
      ..lineTo(103, 69)
      ..quadraticBezierTo(117, 74, 118, 87)
      ..lineTo(124, 150);
    canvas.drawPath(pose, Paint()..color = color.withValues(alpha: .09));
    canvas.drawPath(pose, line);
    canvas.drawPath(
      Path()
        ..moveTo(53, 65)
        ..quadraticBezierTo(72, 92, 91, 65)
        ..moveTo(41, 94)
        ..lineTo(44, 150)
        ..moveTo(103, 94)
        ..lineTo(100, 150),
      line,
    );
  }

  @override
  bool shouldRepaint(_PoseGuide oldDelegate) => color != oldDelegate.color;
}
