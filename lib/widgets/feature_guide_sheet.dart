import 'package:flutter/material.dart';
import '../services/feature_guide_service.dart';
import '../theme/markaz_theme.dart';

/// Menampilkan sheet panduan fitur baru (baik dipicu otomatis sekali saat
/// pertama kali membuka halaman, maupun manual dari tombol `?`).
Future<void> showFeatureGuideSheet(
  BuildContext context,
  FeatureGuideId id,
) async {
  final content = FeatureGuideService.contentFor(id);
  await FeatureGuideService.markSeen(id);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    constraints: BoxConstraints(
      maxWidth: 560,
      maxHeight: MediaQuery.sizeOf(context).height * .85,
    ),
    builder: (_) => FeatureGuideSheet(content: content),
  );
}

/// Cek apakah panduan [id] belum pernah dilihat; jika belum, tampilkan sekali
/// lalu tandai sudah dibaca agar tidak mengganggu pengguna lagi.
Future<void> showFeatureGuideOnceIfNeeded(
  BuildContext context,
  FeatureGuideId id,
) async {
  final shouldShow = await FeatureGuideService.claimFirstView(id);
  if (!shouldShow || !context.mounted) return;
  final content = FeatureGuideService.contentFor(id);
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    constraints: BoxConstraints(
      maxWidth: 560,
      maxHeight: MediaQuery.sizeOf(context).height * .85,
    ),
    builder: (_) => FeatureGuideSheet(content: content),
  );
}

class FeatureGuideSheet extends StatelessWidget {
  const FeatureGuideSheet({super.key, required this.content});

  final FeatureGuideContent content;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: MarkazColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: MarkazColors.gold,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(content.icon, color: MarkazColors.ink),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            content.title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            content.subtitle,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                for (var i = 0; i < content.steps.length; i++)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: MarkazColors.ivory,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: MarkazColors.line),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 13,
                          backgroundColor: MarkazColors.gold,
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: MarkazColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                content.steps[i].title,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: MarkazColors.ink,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                content.steps[i].description,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: MarkazColors.muted,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Mengerti'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
