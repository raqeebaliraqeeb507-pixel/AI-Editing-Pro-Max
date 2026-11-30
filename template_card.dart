import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/template.dart';

class TemplateCard extends StatelessWidget {
  final VideoTemplate template;
  final VoidCallback onUse;
  const TemplateCard({super.key, required this.template, required this.onUse});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onUse,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(fit: StackFit.expand, children: [
          CachedNetworkImage(
            imageUrl: template.thumbUrl,
            fit: BoxFit.cover,
            memCacheWidth: 400,
            placeholder: (_, __) => const ColoredBox(color: Palette.surface),
            errorWidget: (_, __, ___) =>
                const ColoredBox(color: Palette.surface, child: Icon(Icons.broken_image_outlined, color: Palette.muted)),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.center,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xCC000000)],
              ),
            ),
          ),
          Positioned(
            left: 10, right: 10, bottom: 10,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(template.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text('${template.authorName}  |  ${_compact(template.useCount)} uses',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Palette.muted)),
            ]),
          ),
          Positioned(
            top: 8, right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Palette.violet, borderRadius: BorderRadius.circular(20)),
              child: Text('${template.slotCount} clips', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            ),
          ),
        ]),
      ),
    );
  }

  static String _compact(int n) =>
      n >= 1000000 ? '${(n / 1e6).toStringAsFixed(1)}M' : n >= 1000 ? '${(n / 1e3).toStringAsFixed(1)}K' : '$n';
}
