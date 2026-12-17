import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../main.dart';

/// 圆形头像：地址缺失、加载中或加载失败时都显示 [AppIcons.avatarFallback]。
///
/// `CircleAvatar.backgroundImage` 在图片加载失败时不画任何东西，圆里只剩
/// 背景色；而本仓库的 `surfaceContainerHighest` 在亮暗两套色板里都是深色，
/// 于是失败的头像就是一个看不出内容的黑圆（#1146）。这里把三种状态统一到
/// 同一个占位图标：没有地址时直接画，加载中由 `frameBuilder` 画，失败时由
/// `errorBuilder` 画。
class const AvatarImage({
  super.key,
  required final String? imageUrl,
  required final double radius,
  final double? iconSize,
  final ImageProvider Function(String url)? imageProvider,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final fallback = Icon(
      AppIcons.avatarFallback,
      size: iconSize ?? radius,
      // R2.2：`onScrim` 只能压在恒深 `scrim` 上。占位圆取
      // primaryContainer / onPrimaryContainer——与列表卡片、搜索结果、空间页
      // 的头像占位同一对角色，也受 G2 对比度门禁约束。
      color: $styles.colors.scheme.onPrimaryContainer,
    );
    final url = imageUrl;
    final hasUrl = url != null && url.isNotEmpty;
    return SizedBox.square(
      dimension: radius * 2,
      child: ClipOval(
        child: ColoredBox(
          color: $styles.colors.scheme.primaryContainer,
          child: hasUrl
              ? Image(
                  image: _provider(context, url),
                  fit: BoxFit.cover,
                  frameBuilder:
                      (context, child, frame, wasSynchronouslyLoaded) =>
                          frame == null && !wasSynchronouslyLoaded
                          ? Center(child: fallback)
                          : child,
                  errorBuilder: (context, error, stackTrace) =>
                      Center(child: fallback),
                )
              : Center(child: fallback),
        ),
      ),
    );
  }

  ImageProvider _provider(BuildContext context, String url) {
    final build = imageProvider;
    if (build != null) return build(url);
    // 解码分辨率按显示尺寸取，避免把 1080p 头像整张解进内存。
    final pixels = (radius * 2 * MediaQuery.devicePixelRatioOf(context))
        .round();
    return ResizeImage.resizeIfNeeded(
      pixels,
      pixels,
      CachedNetworkImageProvider(url),
    );
  }
}
