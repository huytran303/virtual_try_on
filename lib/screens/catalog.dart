import 'package:flutter/material.dart';

import '../api.dart';
import '../app_state.dart';
import '../common.dart';
import 'account.dart';
import 'auth.dart';
import 'detail.dart';
import 'history.dart';
import 'photo.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  List<Garment>? _garments;
  String? _error;
  String? _category; // null = all

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final garments = await app.api.garments();
      if (mounted) {
        setState(() {
          _garments = garments;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.code);
    }
  }

  Future<void> _select(Garment garment) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => GarmentScreen(garment: garment)));
    _load(); // the catalog may have changed while the user was away (e.g. a garment was hidden)
  }

  Future<void> _openHistory() async {
    if (!app.loggedIn) {
      final ok = await Navigator.of(context)
          .push<bool>(MaterialPageRoute(builder: (_) => const LoginScreen()));
      if (ok != true || !mounted) return;
    }
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const HistoryScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('Mặc Ổn Không?'),
          actions: [
            IconButton(
              tooltip: 'Lịch sử thử đồ',
              icon: const Icon(Icons.history),
              onPressed: _openHistory,
            ),
            IconButton(
              tooltip: app.loggedIn ? 'Tài khoản' : 'Đăng nhập / Đăng ký',
              icon: Icon(
                app.loggedIn
                    ? Icons.account_circle
                    : Icons.account_circle_outlined,
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => app.loggedIn
                      ? const AccountScreen()
                      : const LoginScreen(),
                ),
              ),
            ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  for (final entry in <String?, String>{
                    null: 'Tất cả',
                    ...categoryLabels,
                  }.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(entry.value),
                        selected: _category == entry.key,
                        onSelected: (_) =>
                            setState(() => _category = entry.key),
                      ),
                    ),
                ],
              ),
            ),
            if (app.photo != null) _photoBanner(context),
            Expanded(child: _body(context)),
          ],
        ),
      ),
    );
  }

  Widget _photoBanner(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(
              app.photo!,
              width: 44,
              height: 56,
              fit: BoxFit.cover,
              cacheWidth: 132,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Đang dùng ảnh của bạn. Chọn một mẫu áo để thử tiếp.',
              style: TextStyle(color: scheme.onSecondaryContainer),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const PhotoScreen(photoOnly: true),
              ),
            ),
            child: const Text('Đổi ảnh'),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    final garments = _garments;
    if (garments == null) {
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
                child: const Text('Tải lại danh mục'),
              ),
            ],
          ),
        ),
      );
    }
    final visible = [
      for (final g in garments)
        if (_category == null || g.category == _category) g,
    ];
    if (visible.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Chưa có mẫu áo nào trong nhóm này.'),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 260,
          mainAxisSpacing: 16,
          crossAxisSpacing: 12,
          childAspectRatio: 0.62,
        ),
        itemCount: visible.length,
        itemBuilder: (context, i) =>
            _GarmentCard(garment: visible[i], onTap: () => _select(visible[i])),
      ),
    );
  }
}

class _GarmentCard extends StatelessWidget {
  const _GarmentCard({required this.garment, required this.onTap});

  final Garment garment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: 'Xem ${garment.name}',
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SizedBox(
                width: double.infinity,
                child: PhotoFrame(child: GarmentImage(garment.imageUrl)),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              garment.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
            Text(
              categoryLabels[garment.category] ?? garment.category,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
