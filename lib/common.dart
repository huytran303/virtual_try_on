import 'package:flutter/material.dart';

import 'api.dart';
import 'app_state.dart';
import 'theme.dart';

const categoryLabels = {
  'MEN_OUTFIT': 'Bộ nam',
  'WOMEN_OUTFIT': 'Bộ nữ',
  'TSHIRT': 'Áo thun',
  'SHIRT': 'Sơ mi',
  'POLO': 'Polo',
};

const ratingLabels = {'OK': 'Ổn', 'NOT_OK': 'Không ổn'};

const statusLabels = {
  'QUEUED': 'Đang chờ',
  'PROCESSING': 'Đang xử lý',
  'COMPLETED': 'Hoàn tất',
  'FAILED': 'Không thành công',
};

/// Vietnamese text for every API and client error code. Each message says what the user can do next.
String errorMessage(String code) => switch (code) {
  'NETWORK' => 'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.',
  'SERVER_ERROR' ||
  'INTERNAL_ERROR' => 'Máy chủ đang gặp sự cố. Vui lòng thử lại sau ít phút.',
  'UNAUTHENTICATED' => 'Phiên đăng nhập đã hết hạn. Đăng nhập lại để tiếp tục.',
  'EMAIL_REQUIRED' => 'Nhập email của bạn.',
  'EMAIL_INVALID' => 'Email chưa đúng định dạng, ví dụ ten@example.com.',
  'EMAIL_TAKEN' =>
    'Email này đã có tài khoản. Hãy đăng nhập hoặc dùng email khác.',
  'PASSWORD_REQUIRED' => 'Nhập mật khẩu.',
  'PASSWORD_TOO_SHORT' => 'Mật khẩu cần ít nhất 8 ký tự.',
  'PASSWORD_TOO_LONG' => 'Mật khẩu tối đa 128 ký tự.',
  'CURRENT_PASSWORD_WRONG' =>
    'Mật khẩu hiện tại chưa đúng. Kiểm tra lại rồi thử lần nữa.',
  'INVALID_CREDENTIALS' =>
    'Email hoặc mật khẩu chưa đúng. Kiểm tra lại rồi thử lần nữa.',
  'VALIDATION_FAILED' ||
  'REQUEST_INVALID' => 'Thông tin chưa hợp lệ. Kiểm tra lại rồi thử lần nữa.',
  'IMAGE_REQUIRED' ||
  'IMAGE_EMPTY' => 'Ảnh bị trống. Hãy chụp hoặc chọn ảnh khác.',
  'IMAGE_CORRUPT' => 'Không đọc được ảnh này. Hãy chụp hoặc chọn ảnh khác.',
  'IMAGE_FORMAT_UNSUPPORTED' =>
    'Chỉ hỗ trợ ảnh JPEG hoặc PNG. Hãy chọn ảnh khác.',
  'HEIC_NOT_SUPPORTED' => 'Ảnh HEIC chưa được hỗ trợ. Hãy chụp trực tiếp trong ứng dụng hoặc chọn ảnh JPEG/PNG.',
  'IMAGE_TOO_LARGE' => 'Ảnh vượt quá 10 MB. Hãy chọn ảnh nhẹ hơn.',
  'IMAGE_TOO_SMALL' =>
    'Ảnh quá nhỏ, mỗi cạnh cần ít nhất 256 px. Hãy chọn ảnh rõ hơn.',
  'IMAGE_DIMENSIONS_TOO_LARGE' =>
    'Ảnh quá lớn, mỗi cạnh tối đa 6000 px. Hãy chọn ảnh nhỏ hơn.',
  'CAMERA_DENIED' => 'Ứng dụng chưa được phép dùng camera. Mở Cài đặt để cấp quyền, hoặc chọn ảnh từ thư viện.',
  'PHOTOS_DENIED' => 'Ứng dụng chưa được phép truy cập thư viện ảnh. Mở Cài đặt để cấp quyền rồi thử lại.',
  'CAMERA_UNAVAILABLE' =>
    'Không mở được camera trên thiết bị này. Hãy chọn ảnh từ thư viện.',
  'PICKER_FAILED' => 'Không lấy được ảnh. Hãy thử lại.',
  'GARMENT_REQUIRED' =>
    'Bạn chưa chọn áo. Quay lại để chọn một mẫu hoặc tải ảnh áo của bạn.',
  'GARMENT_NOT_FOUND' || 'GARMENT_UNAVAILABLE' || 'GARMENT_IMAGE_MISSING' =>
    'Mẫu áo này hiện không còn trong danh mục. Hãy chọn mẫu khác.',
  'IDEMPOTENCY_KEY_REUSED' || 'IDEMPOTENCY_KEY_REQUIRED' =>
    'Yêu cầu chưa gửi được. Bấm "Thử áo này" lần nữa.',
  'JOB_CREATE_FAILED' => 'Máy chủ chưa lưu được ảnh. Ảnh và áo vẫn được giữ, bạn hãy thử lại sau ít phút.',
  'JOB_NOT_FOUND' => 'Lượt thử này không còn tồn tại.',
  'JOB_NOT_FINISHED' =>
    'Lượt thử đang xử lý nên chưa xóa được. Hãy đợi hoàn tất rồi xóa.',
  'JOB_NOT_COMPLETED' => 'Chỉ đánh giá được lượt thử đã có ảnh kết quả.',
  'RATING_INVALID' => 'Đánh giá chưa hợp lệ. Hãy chọn "Ổn" hoặc "Không ổn".',
  'RESULT_NOT_AVAILABLE' =>
    'Ảnh kết quả không còn trên máy chủ. Bạn có thể thử lại mẫu áo này.',
  'NO_PERSON_DETECTED' => 'AI chưa nhận ra người trong ảnh. Hãy dùng ảnh một người, đủ sáng, thấy rõ vùng cần thử đồ rồi thử lại.',
  'IMAGE_REJECTED' =>
    'AI không xử lý được ảnh này. Hãy đổi ảnh khác rồi thử lại.',
  'CONTENT_REJECTED' => 'Ảnh không phù hợp để thử đồ. Hãy đổi ảnh khác.',
  'PROVIDER_OUT_OF_CREDITS' => 'Dịch vụ AI đã hết lượt xử lý. Vui lòng báo nhóm phát triển và thử lại sau.',
  'PROVIDER_BUSY' => 'Dịch vụ AI đang quá tải. Đợi một lát rồi bấm thử lại.',
  'PROVIDER_TIMEOUT' =>
    'AI xử lý quá lâu nên lượt thử đã dừng. Bạn có thể thử lại.',
  'PROVIDER_UNCERTAIN' => 'Kết nối tới dịch vụ AI bị gián đoạn nên lượt thử đã dừng. Bạn có thể thử lại khi sẵn sàng.',
  'INTERRUPTED' => 'Máy chủ khởi động lại khi đang xử lý. Bạn hãy thử lại.',
  'SAVE_DENIED' => 'Ứng dụng chưa được phép lưu ảnh. Mở Cài đặt để cấp quyền Ảnh rồi bấm lưu lại.',
  'SAVE_NO_SPACE' => 'Thiết bị không đủ dung lượng để lưu ảnh.',
  'SAVE_FAILED' => 'Chưa lưu được ảnh trên thiết bị này. Hãy thử lại.',
  _ => 'Thử đồ chưa thành công. Bạn có thể thử lại.',
};

String formatTime(DateTime time) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(time.hour)}:${two(time.minute)} · ${two(time.day)}/${two(time.month)}/${time.year}';
}

/// Inline error block: says what went wrong and what to do, right where the user is looking.
class ErrorNote extends StatelessWidget {
  const ErrorNote(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: scheme.onErrorContainer, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              errorMessage(code),
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rounded image frame used for every large photo in the app.
class PhotoFrame extends StatelessWidget {
  const PhotoFrame({
    super.key,
    required this.child,
    this.radius = 8,
    this.background,
  });

  final Widget child;
  final double radius;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color:
            background ?? Theme.of(context).colorScheme.surfaceContainerHighest,
        child: child,
      ),
    );
  }
}

/// Garment reference image with a clear fallback when the file is missing or cannot be loaded.
/// Catalog images are public; a garment photo uploaded by the user sits behind the API and needs the session.
class GarmentImage extends StatelessWidget {
  const GarmentImage(this.url, {super.key});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      headers: url.contains('/api/') ? app.api.authHeaders : null,
      fit: BoxFit.contain,
      frameBuilder: (_, child, frame, synchronous) => synchronous
          ? child
          : AnimatedOpacity(
              duration: const Duration(milliseconds: 180),
              opacity: frame == null ? 0 : 1,
              child: child,
            ),
      errorBuilder: (context, error, stack) => Center(
        child: Icon(
          Icons.checkroom,
          size: 40,
          color: Theme.of(context).colorScheme.outline,
          semanticLabel: 'Chưa có ảnh',
        ),
      ),
    );
  }
}

class FilterStrip extends StatelessWidget {
  const FilterStrip({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });
  final Map<String, String> labels;
  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final entry in <String?, String>{
            null: 'Tất cả',
            ...labels,
          }.entries)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ChoiceChip(
                selected: entry.key == selected,
                onSelected: (_) => onChanged(entry.key),
                label: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 2,
                        color: entry.key == selected ? ink : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Text(entry.value),
                ),
                labelPadding: EdgeInsets.zero,
                padding: EdgeInsets.zero,
                labelStyle: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: entry.key == selected ? ink : muted,
                ),
                backgroundColor: paper,
                selectedColor: paper,
                shape: const RoundedRectangleBorder(),
                side: BorderSide.none,
                showCheckmark: false,
              ),
            ),
        ],
      ),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding, this.onTap});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: rule),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
      ),
    );
  }
}

class JobGarmentImage extends StatelessWidget {
  const JobGarmentImage(this.job, {super.key});
  final TryOnJob job;
  @override
  Widget build(BuildContext context) {
    final first = GarmentImage(job.garment.imageUrl);
    if (job.bottomUrl == null) return first;
    return Column(
      children: [
        Expanded(child: first),
        Expanded(child: GarmentImage(job.bottomUrl!)),
      ],
    );
  }
}
