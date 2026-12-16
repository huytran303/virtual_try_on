import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';

import '../api.dart';
import '../app_state.dart';
import '../common.dart';
import '../theme.dart';
import 'auth.dart';
import 'confirm.dart';
import 'photo.dart';

/// One try-on job from start to finish: processing, result or failure. Driven only by the job's real
/// status on the server, so it works the same right after submitting and when reopened from history.
class JobScreen extends StatefulWidget {
  const JobScreen({super.key, required this.jobId, this.initial});

  final String jobId;
  final TryOnJob? initial;

  @override
  State<JobScreen> createState() => _JobScreenState();
}

class _JobScreenState extends State<JobScreen> {
  static const _pollEvery = Duration(seconds: 2);

  TryOnJob? _job;
  Uint8List? _result;
  Timer? _timer;
  bool _offline = false; // last status check failed; still retrying
  String? _blocked; // error that polling cannot recover from on its own
  bool _resultFailed = false;
  bool _rating = false;
  bool _saving = false;
  String? _saveError;
  bool _saved = false;

  Uint8List? get _original => app.originals[widget.jobId];

  @override
  void initState() {
    super.initState();
    _job = widget.initial;
    _poll();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    _timer?.cancel();
    try {
      final job = await app.api.job(widget.jobId);
      if (!mounted) return;
      setState(() {
        _job = job;
        _offline = false;
        _blocked = null;
      });
      if (job.failed) app.jobFailed(job.id);
      if (job.completed) _loadResult();
      if (job.finished) return;
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code != 'NETWORK' && e.code != 'SERVER_ERROR') {
        setState(() => _blocked = e.code);
        return;
      }
      setState(
        () => _offline = true,
      ); // keep polling; the job carries on server-side regardless
    }
    _timer = Timer(_pollEvery, _poll);
  }

  Future<void> _loadResult() async {
    setState(() => _resultFailed = false);
    try {
      final bytes = await app.api.resultImage(widget.jobId);
      if (mounted) setState(() => _result = bytes);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(
        () => e.code == 'UNAUTHENTICATED'
            ? _blocked = e.code
            : _resultFailed = true,
      );
    }
  }

  Future<void> _signInAgain() async {
    final job = await withAuth(context, () => app.api.job(widget.jobId));
    if (job != null && mounted) _poll();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _saveError = null;
      _saved = false;
    });
    String? error;
    try {
      await Gal.putImageBytes(
        _result!,
        name: 'mac-on-khong-${widget.jobId.substring(0, 8)}',
      );
    } on GalException catch (e) {
      error = switch (e.type) {
        GalExceptionType.permissionDenied => 'SAVE_DENIED',
        GalExceptionType.notEnoughSpace => 'SAVE_NO_SPACE',
        _ => 'SAVE_FAILED',
      };
    } catch (_) {
      error = 'SAVE_FAILED';
    }
    if (mounted) {
      setState(() {
        _saving = false;
        _saveError = error;
        _saved = error == null;
      });
    }
  }

  Future<void> _rate(String? value) async {
    setState(() => _rating = true);
    try {
      final job = await withAuth(
        context,
        () => app.api.rate(widget.jobId, value),
      );
      if (job != null && mounted) setState(() => _job = job);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errorMessage(e.code))));
      }
    } finally {
      if (mounted) setState(() => _rating = false);
    }
  }

  void _toCatalog() => Navigator.of(context).popUntil((route) => route.isFirst);

  void _restart(Widget screen) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => screen),
      (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;
    final title = job == null
        ? 'Lượt thử'
        : job.completed
        ? 'Kết quả'
        : job.failed
        ? 'Chưa thử được'
        : 'Đang thử đồ';
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: _blocked != null
              ? _blockedView()
              : job == null
              ? _waiting('Đang tải lượt thử…')
              : job.completed
              ? _completed(job)
              : job.failed
              ? _failed(job)
              : _processing(job),
        ),
      ),
    );
  }

  Widget _waiting(String text) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(text),
        if (_offline) ...[
          const SizedBox(height: 16),
          const ErrorNote('NETWORK'),
        ],
      ],
    ),
  );

  Widget _blockedView() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ErrorNote(_blocked!),
      const SizedBox(height: 16),
      if (_blocked == 'UNAUTHENTICATED')
        FilledButton(
          onPressed: _signInAgain,
          child: const Text('Đăng nhập lại'),
        )
      else
        FilledButton(onPressed: _toCatalog, child: const Text('Về danh mục')),
    ],
  );

  Widget _processing(TryOnJob job) {
    final theme = Theme.of(context);
    final original = _original;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: PhotoFrame(
            radius: 10,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (original != null)
                  Opacity(
                    opacity: 0.45,
                    child: Image.memory(original, fit: BoxFit.cover),
                  )
                else
                  JobGarmentImage(job),
                const Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: card,
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(18),
                      child: CircularProgressIndicator(strokeWidth: 3),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Semantics(
          liveRegion: true,
          child: Text(
            'Lên đồ một chút…',
            textAlign: TextAlign.center,
            style: display(24),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          job.status == 'QUEUED'
              ? 'Đang chờ đến lượt · ${job.displayName}'
              : 'AI đang xử lý · ${job.displayName}',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        if (_offline)
          const ErrorNote('NETWORK')
        else
          Text(
            'Bạn có thể rời màn hình này. Lượt thử vẫn tiếp tục và nằm trong Lịch sử.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        if (_offline)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Lượt thử vẫn đang chạy trên máy chủ. Ứng dụng tự kiểm tra lại mỗi vài giây.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  Widget _completed(TryOnJob job) {
    final original = _original, result = _result;
    final theme = Theme.of(context);
    final Widget image;
    if (result != null) {
      image = Image.memory(
        result,
        fit: BoxFit.contain,
        semanticLabel: 'Ảnh thử ${job.displayName}',
        errorBuilder: (context, error, stack) => const Center(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: ErrorNote('RESULT_NOT_AVAILABLE'),
          ),
        ),
      );
    } else if (_resultFailed) {
      image = Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Chưa tải được ảnh kết quả. Kiểm tra mạng rồi tải lại.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: _loadResult,
                child: const Text('Tải lại ảnh'),
              ),
            ],
          ),
        ),
      );
    } else {
      image = const Center(child: CircularProgressIndicator());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: PhotoFrame(child: image)),
        const SizedBox(height: 14),
        Text(
          job.displayName,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        // Tapping the selected answer again clears the rating.
        SegmentedButton<String>(
          segments: [
            for (final entry in ratingLabels.entries)
              ButtonSegment(
                value: entry.key,
                label: Text(entry.value),
                icon: Icon(
                  entry.key == 'OK'
                      ? Icons.thumb_up_outlined
                      : Icons.thumb_down_outlined,
                ),
              ),
          ],
          selected: {?job.rating},
          emptySelectionAllowed: true,
          showSelectedIcon: false,
          onSelectionChanged: _rating
              ? null
              : (selection) => _rate(selection.firstOrNull),
        ),
        const SizedBox(height: 12),
        if (_saveError != null) ...[
          ErrorNote(_saveError!),
          const SizedBox(height: 12),
        ],
        FilledButton(
          onPressed: _toCatalog,
          child: Text(
            job.scope == TryScope.top ? 'Thử áo khác' : 'Thử đồ khác',
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: result == null || _saving ? null : _save,
                icon: Icon(_saved ? Icons.check : Icons.download_outlined),
                label: FittedBox(
                  child: Text(
                    _saving
                        ? 'Đang lưu…'
                        : _saved
                        ? 'Đã lưu'
                        : 'Lưu ảnh',
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: original == null || result == null
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              CompareScreen(before: original, after: result),
                        ),
                      ),
                icon: const Icon(Icons.compare),
                label: const Text('So sánh'),
              ),
            ),
          ],
        ),
        // The server deletes the person photo once the job ends, so only this session's photos can be compared.
        if (original == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Không còn ảnh gốc trên máy này nên chưa so sánh được. Ảnh gốc chỉ được giữ trong lần mở ứng dụng khi bạn thử.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  Widget _failed(TryOnJob job) {
    final original = _original;
    final canRetry =
        app.photo != null && (app.garment != null || app.garmentPhoto != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Keep both inputs on screen so the user can see what to fix.
        Expanded(
          child: Row(
            children: [
              if (original != null) ...[
                Expanded(
                  child: PhotoFrame(
                    child: Image.memory(
                      original,
                      fit: BoxFit.cover,
                      height: double.infinity,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: PhotoFrame(
                  child: SizedBox.expand(child: JobGarmentImage(job)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ErrorNote(job.errorCode ?? 'UNKNOWN'),
        const SizedBox(height: 12),
        if (canRetry) ...[
          FilledButton(
            onPressed: () => _restart(const ConfirmScreen()),
            child: const Text('Thử lại'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _restart(const PhotoScreen()),
            child: const Text('Đổi ảnh'),
          ),
          const SizedBox(height: 8),
        ],
        OutlinedButton(
          onPressed: _toCatalog,
          child: Text(
            canRetry
                ? (job.scope == TryScope.top ? 'Đổi áo' : 'Đổi đồ')
                : 'Về danh mục',
          ),
        ),
      ],
    );
  }
}

/// Before/after slider over the in-memory original photo and the result.
class CompareScreen extends StatefulWidget {
  const CompareScreen({super.key, required this.before, required this.after});

  final Uint8List before;
  final Uint8List after;

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  double _split = 0.5;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget tag(String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: const ShapeDecoration(
        color: Color(0xb31b1714),
        shape: StadiumBorder(),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(color: Colors.white),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('So sánh')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: PhotoFrame(
                  radius: 10,
                  child: LayoutBuilder(
                    builder: (context, box) => GestureDetector(
                      onHorizontalDragUpdate: (d) => setState(
                        () => _split = (d.localPosition.dx / box.maxWidth)
                            .clamp(0.0, 1.0),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.memory(
                            widget.after,
                            fit: BoxFit.contain,
                            semanticLabel: 'Ảnh thử',
                          ),
                          // The original covers the left part, up to the divider.
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            child: ClipRect(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                widthFactor: _split,
                                child: SizedBox(
                                  width: box.maxWidth,
                                  child: Image.memory(
                                    widget.before,
                                    fit: BoxFit.contain,
                                    semanticLabel: 'Ảnh gốc',
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: box.maxWidth * _split - 1,
                            top: 0,
                            bottom: 0,
                            child: Container(width: 2, color: Colors.white),
                          ),
                          Positioned(left: 12, top: 12, child: tag('Trước')),
                          Positioned(right: 12, top: 12, child: tag('Sau')),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Slider(
                value: _split,
                semanticFormatterCallback: (v) =>
                    'Ảnh gốc ${(v * 100).round()}%',
                onChanged: (value) => setState(() => _split = value),
              ),
              Text(
                'Kéo thanh trượt hoặc vuốt trên ảnh: bên trái là ảnh gốc, bên phải là ảnh thử.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
