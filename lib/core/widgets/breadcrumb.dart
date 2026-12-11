import 'package:flutter/material.dart';

class BreadcrumbItem {
  final String label;
  final VoidCallback? onTap;
  final bool isCurrent;

  BreadcrumbItem({
    required this.label,
    this.onTap,
    this.isCurrent = false,
  });
}

class BreadcrumbBar extends StatelessWidget {
  final List<BreadcrumbItem> segments;
  final String separator;
  final int maxItems;

  const BreadcrumbBar({
    super.key,
    required this.segments,
    this.separator = ' > ',
    this.maxItems = 5,
  });

  @override
  Widget build(BuildContext context) {
    if (segments.isEmpty) return const SizedBox.shrink();

    final displaySegments = _collapseSegments(segments, maxItems);

    return SizedBox(
      height: 40,
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < displaySegments.length; i++) ...[
                if (i > 0) Text(separator),
                _buildSegment(context, displaySegments[i]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<BreadcrumbItem> _collapseSegments(List<BreadcrumbItem> segments, int max) {
    if (segments.length <= max) return segments;

    // When max is 1, show only the current (last) segment
    if (max <= 1) {
      return segments.isNotEmpty ? [segments.last] : [];
    }

    // When max is 2, show first and last segments (no ellipsis slot)
    if (max == 2) {
      return segments.length >= 2
          ? [segments.first, segments.last]
          : [segments.first];
    }

    // Normal case: first, ellipsis, and (max - 2) from the end
    final collapsed = [
      segments.first,
      BreadcrumbItem(label: '…', onTap: null),
      ...segments.sublist(segments.length - (max - 2)),
    ];
    return collapsed;
  }

  Widget _buildSegment(BuildContext context, BreadcrumbItem segment) {
    final theme = Theme.of(context);
    if (segment.isCurrent) {
      return Text(
        segment.label,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurface,
        ),
      );
    }
    return InkWell(
      onTap: segment.onTap,
      child: Text(
        segment.label,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class BreadcrumbsAppBar extends StatelessWidget implements PreferredSizeWidget {
  final List<BreadcrumbItem> breadcrumbs;
  final String separator;
  final Widget? title;
  final List<Widget>? actions;
  final VoidCallback? onBack;

  final PreferredSizeWidget? bottom;

  const BreadcrumbsAppBar({
    super.key,
    required this.breadcrumbs,
    this.separator = ' > ',
    this.title,
    this.actions,
    this.onBack,
    this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: onBack != null
          ? IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: onBack,
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            )
          : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (breadcrumbs.isNotEmpty)
            BreadcrumbBar(segments: breadcrumbs, separator: separator),
          const SizedBox(height: 4),
          title ?? const SizedBox.shrink(),
        ],
      ),
      actions: actions,
      bottom: bottom,
    );
  }

  @override
  Size get preferredSize => Size(
      double.infinity,
      kToolbarHeight + 40 + (bottom?.preferredSize.height ?? 0),
    );
}
