import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_labels.dart';
import '../domain/message.dart';

/// Foto a pantalla completa con zoom.
class ImageViewerScreen extends StatelessWidget {
  const ImageViewerScreen({
    super.key,
    required this.message,
    required this.senderName,
  });

  final Message message;
  final String senderName;

  @override
  Widget build(BuildContext context) {
    final at = message.createdAt;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.black,
      appBar: AppBar(
        backgroundColor: AppColors.black,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(senderName, style: text.titleMedium),
            if (at != null)
              Text(
                '${DateLabels.daySeparator(at, DateTime.now())}, '
                '${DateLabels.time(at)}',
                style: text.labelSmall!.copyWith(color: AppColors.greyLight),
              ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              maxScale: 5,
              child: Center(
                child: Hero(
                  tag: message.id,
                  child: CachedNetworkImage(
                    imageUrl: message.attachment!.url,
                    fit: BoxFit.contain,
                    errorWidget: (_, _, _) => const Icon(
                      Icons.broken_image_outlined,
                      color: AppColors.greyLight,
                      size: 48,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (message.text?.isNotEmpty ?? false)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(message.text!, style: text.bodyLarge),
              ),
            ),
        ],
      ),
    );
  }
}
