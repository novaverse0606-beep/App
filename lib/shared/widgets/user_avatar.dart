import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// Anillo de historias alrededor del avatar.
enum StoryRing { none, unseen, seen }

/// Avatar circular: foto (con caché) o iniciales; punto lima de "en línea"
/// y anillo de historias opcionales.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.initials,
    this.photoUrl,
    this.size = 48,
    this.online = false,
    this.storyRing = StoryRing.none,
    this.icon,
  });

  final String initials;
  final String? photoUrl;
  final double size;
  final bool online;
  final StoryRing storyRing;

  /// Icono en lugar de iniciales (p. ej. grupos sin foto).
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ringWidth = storyRing == StoryRing.none
        ? 0.0
        : (size * 0.05).clamp(2.0, 3.0);
    final gap = storyRing == StoryRing.none ? 0.0 : ringWidth;
    final inner = size - (ringWidth + gap) * 2;

    Widget fallback() => Container(
      color: AppColors.greyMid,
      alignment: Alignment.center,
      child: icon != null
          ? Icon(icon, size: inner * 0.5, color: AppColors.greyLight)
          : Text(
              initials,
              maxLines: 1,
              style: TextStyle(
                fontSize: inner * 0.36,
                fontWeight: FontWeight.w600,
                color: AppColors.white,
              ),
            ),
    );

    final url = photoUrl;
    Widget avatar = ClipOval(
      child: SizedBox.square(
        dimension: inner,
        child: url == null || url.isEmpty
            ? fallback()
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                // Decodifica al tamaño mostrado: menos memoria.
                memCacheWidth: (inner * MediaQuery.devicePixelRatioOf(context))
                    .round(),
                fadeInDuration: const Duration(milliseconds: 150),
                placeholder: (_, _) => fallback(),
                errorWidget: (_, _, _) => fallback(),
              ),
      ),
    );

    if (storyRing != StoryRing.none) {
      avatar = Container(
        padding: EdgeInsets.all(gap),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            width: ringWidth,
            color: storyRing == StoryRing.unseen
                ? AppColors.lime
                : AppColors.greyMid,
          ),
        ),
        child: avatar,
      );
    }

    final dot = (size * 0.26).clamp(10.0, 16.0);
    return Semantics(
      label: online ? 'En línea' : null,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Center(child: avatar),
            if (online)
              Positioned(
                right: storyRing == StoryRing.none ? 0 : gap,
                bottom: storyRing == StoryRing.none ? 0 : gap,
                child: Container(
                  key: const ValueKey('online-dot'),
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    color: AppColors.lime,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.black, width: 2.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
