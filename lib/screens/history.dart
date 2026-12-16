import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../api.dart';
import '../app_state.dart';
import '../common.dart';
import 'auth.dart';
import 'job.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<TryOnJob>? _jobs;
  String? _error;
  String? _rating; // filter: null = all, else OK / NOT_OK
  // ponytail: thumbnails download the full result once per visit; add a thumbnail endpoint if history grows long.
  final Map<String, Future<Uint8List>> _thumbnails = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final jobs = await withAuth(context, app.api.history);
      if (!mounted) return;
      if (jobs == null) {
        Navigator.of(context).pop(); // the user chose not to sign in again
        return;
      }
      setState(() {
        _jobs = jobs;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.code);
    }
  }

  Future<void> _delete(TryOnJob job) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa lượt thử này?'),
        content: Text(
          'Ảnh thử "${job.displayName}" sẽ bị xóa khỏi máy chủ và không khôi phục được.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    String? error;
    try {
      await withAuth(context, () async {
        await app.api.deleteJob(job.id);
        return true;
      });
    } on ApiException catch (e) {
      if (e.code != 'JOB_NOT_FOUND') {
        error = e.code; // already gone is as good as deleted
      }
    }
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(errorMessage(error))));
    }
    _thumbnails.remove(job.id);
    await _load();
  }

  Future<void> _open(TryOnJob job) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => JobScreen(jobId: job.id, initial: job),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lịch sử thử đồ')),
      body: SafeArea(child: _body(context)),
    );
  }

  Widget _body(BuildContext context) {
    final jobs = _jobs;
    if (jobs == null) {
      if (_error == null) {
        return const Center(child: CircularProgressIndicator());
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ErrorNote(_error!),
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: () {
                  setState(() => _error = null);
                  _load();
                },
                child: const Text('Tải lại'),
              ),
            ],
          ),
        ),
      );
    }
    if (jobs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: Theme.of(context)
                    .colorScheme
                    .secondaryContainer,
                child: Icon(
                  Icons.checkroom,
                  size: 36,
                  color: Theme.of(context).colorScheme.tertiary,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Bạn chưa có lượt thử nào.',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 20),
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Chọn áo để thử'),
              ),
            ],
          ),
        ),
      );
    }
    final visible = [
      for (final job in jobs)
        if (_rating == null || job.rating == _rating) job,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: FilterStrip(
            labels: ratingLabels,
            selected: _rating,
            onChanged: (value) => setState(() => _rating = value),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: visible.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: const [
                      Text(
                        'Không có lượt thử nào được đánh giá như vậy.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 14),
                    itemBuilder: (context, i) => _row(context, visible[i]),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, TryOnJob job) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (Color background, Color foreground) = job.completed
        ? (scheme.primaryContainer, scheme.onPrimaryContainer)
        : job.failed
        ? (scheme.errorContainer, scheme.onErrorContainer)
        : (scheme.secondaryContainer, scheme.onSecondaryContainer);
    return Panel(
      onTap: () => _open(job),
      padding: const EdgeInsets.fromLTRB(10, 10, 2, 10),
      child: Row(
        children: [
          SizedBox(
            width: 60,
            height: 80,
            child: PhotoFrame(radius: 14, child: JobGarmentImage(job)),
          ),
          if (job.completed) ...[
            const SizedBox(width: 8),
            SizedBox(
              width: 60,
              height: 80,
              child: PhotoFrame(
                radius: 14,
                child: FutureBuilder<Uint8List>(
                  future: _thumbnails[job.id] ??= app.api.resultImage(job.id),
                  builder: (context, snapshot) => snapshot.hasData
                      ? Image.memory(
                          snapshot.data!,
                          fit: BoxFit.cover,
                          cacheWidth: 180,
                          semanticLabel: 'Ảnh thử',
                        )
                      : Icon(
                          snapshot.hasError
                              ? Icons.broken_image_outlined
                              : Icons.image_outlined,
                          color: scheme.outline,
                        ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  formatTime(job.createdAt),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _badge(
                      statusLabels[job.status] ?? job.status,
                      background,
                      foreground,
                    ),
                    if (job.rating != null)
                      _badge(
                        ratingLabels[job.rating] ?? job.rating!,
                        scheme.tertiaryContainer,
                        scheme.onTertiaryContainer,
                        job.rating == 'OK'
                            ? Icons.thumb_up_outlined
                            : Icons.thumb_down_outlined,
                      ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: job.finished
                ? 'Xóa lượt thử'
                : 'Đang xử lý, chưa xóa được',
            icon: const Icon(Icons.delete_outline),
            onPressed: job.finished ? () => _delete(job) : null,
          ),
        ],
      ),
    );
  }

  Widget _badge(
    String text,
    Color background,
    Color foreground, [
    IconData? icon,
  ]) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: ShapeDecoration(
      color: background,
      shape: const StadiumBorder(),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 12, color: foreground),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: foreground),
        ),
      ],
    ),
  );
}
