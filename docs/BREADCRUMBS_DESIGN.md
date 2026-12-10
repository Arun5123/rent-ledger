# Breadcrumb Design Analysis

## Overview

This document analyzes the navigation flow and identifies optimal breadcrumb placement points for the RentLedger app. Breadcrumbs provide users with context about their location in the app hierarchy and enable quick navigation to parent screens.

## Navigation Flow Analysis

The app uses `go_router` with a `StatefulShellRoute.indexedStack` for the main navigation tabs (Dashboard, Properties, Reports, Settings). Nested navigations occur within branches for properties.

### Main Navigation Routes

| Parent | Child Routes | Breadcrumb Needed |
|--------|--------------|-------------------|
| Dashboard | Properties, Reports, Settings | No (top-level tab) |
| Properties | PropertyDetail → Tenant workflows | Yes |
| Reports | Filtering screens | Contextual |
| Settings | Sub-settings | Contextual |
| History | Past tenants list | No (top-level tab) |

### Property Branch Navigation Tree

```
/splash                   → No breadcrumb (initial route)
/auth                     → No breadcrumb (auth flow)
/onboarding               → No breadcrumb (first-run flow)
/dashboard                → No breadcrumb (entry point after auth)
/properties               → No breadcrumb (top-level tab)
/properties/new           → Properties > New Property
/properties/:propertyId   → Properties > {propertyName}
  ├─ /edit                 → Properties > {propertyName} > Edit
  ├─ /tenants/new          → Properties > {propertyName} > Add tenant
  └─ /tenants/:tenantId   → Properties > {propertyName} > {tenantName}
     ├─ /edit              → Properties > {propertyName} > {tenantName} > Edit
     ├─ /exit              → Properties > {propertyName} > {tenantName} > Exit
     └─ /history           → Properties > {propertyName} > {tenantName} > History
/tenants/history           → No breadcrumb (top-level tab - tenant history)
/reports                   → No breadcrumb (top-level tab)
/settings                  → No breadcrumb (top-level tab)
```

## Breadcrumb Placement Priority Matrix

| Screen | Priority | Route Pattern | Parent Path | Rationale |
|--------|----------|---------------|-------------|-----------|
| PropertyDetailScreen | High | `/properties/:propertyId` | Properties | Users need to know which property they're viewing |
| PropertyFormScreen | High | `/properties/:propertyId/edit` or `/properties/new` | Property | Context of modification |
| TenantOnboardingScreen | High | `/properties/:propertyId/tenants/new` | Property | Shows property context, confirms tenant location |
| TenantEditScreen | High | `/properties/:propertyId/tenants/:tenantId/edit` | Property > Tenant | Full navigation trail |
| TenantExitWizardScreen | High | `/properties/:propertyId/tenants/:tenantId/exit` | Property > Tenant | Complex wizard needs context |
| TenantRentHistoryScreen | Medium | `/tenants/:tenantId/history` | Tenant | Accessed from multiple entry points |

## Recommended Breadcrumb Patterns

### Pattern A: Property Detail Context

```
Properties > Flat 101, 5th Floor
```
**Usage**: PropertyDetailScreen, PropertyFormScreen (edit mode)

### Pattern B: Tenant Context

```
Properties > Flat 101, 5th Floor > John Doe
```
**Usage**: TenantOnboardingScreen, TenantEditScreen, TenantExitWizardScreen, TenantRentHistoryScreen

### Pattern C: Wizard Steps

```
Properties > Flat 101, 5th Floor > John Doe > Exit (step 1/4)
```
**Usage**: TenantExitWizardScreen (shows current step position)

## Implementation Design

### Widget: `BreadcrumbBar`

A reusable widget in `lib/core/widgets/breadcrumb.dart`:

```dart
/// A horizontal breadcrumb navigation bar showing user location in the app.
/// 
/// Breadcrumbs are displayed as a trail of selectable segments. The last
/// segment is always the current page and is not tappable.
class BreadcrumbBar extends StatelessWidget {
  const BreadcrumbBar({
    super.key,
    required this.segments,
    this.separator = ' > ',
    this.maxItems = 5,
  });

  /// List of breadcrumb segments. The last item represents current location.
  final List<BreadcrumbItem> segments;
  
  /// String displayed between segments.
  final String separator;
  
  /// Maximum number of visible items. Older items are collapsed with '…'.
  final int maxItems;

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

  List<BreadcrumbItem> _collapseSegments(List<BreadcrumbItem> items, int max) {
    if (items.length <= max) return items;
    
    final collapsed = <BreadcrumbItem>[];
    final leading = items.sublist(0, (max - 2) ~/ 2);
    final trailing = items.sublist(items.length - (max - 1) ~/ 2);
    
    collapsed.addAll(leading);
    collapsed.add(const BreadcrumbItem(label: '…', isCurrent: false, onTap: null));
    collapsed.addAll(trailing.take(max - collapsed.length));
    return collapsed;
  }

  Widget _buildSegment(BuildContext context, BreadcrumbItem item) {
    final theme = Theme.of(context);
    final isCurrent = item.isCurrent;
    
    return GestureDetector(
      onTap: isCurrent ? null : item.onTap,
      child: Text(
        item.label,
        style: TextStyle(
          color: isCurrent 
              ? null 
              : theme.colorScheme.primary,
          fontWeight: isCurrent ? FontWeight.w600 : FontWeight.normal,
          decoration: isCurrent ? TextDecoration.underline : null,
        ),
      ),
    );
  }
}

/// Represents a single breadcrumb segment.
class BreadcrumbItem {
  BreadcrumbItem({
    required this.label,
    this.isCurrent = false,
    this.onTap,
  });

  /// Display text for the breadcrumb.
  final String label;
  
  /// Whether this segment represents the current page.
  final bool isCurrent;
  
  /// Callback when the segment is tapped.
  final GestureTapCallback? onTap;
}
```

### Widget: `BreadcrumbsAppBar`

Extended AppBar with integrated breadcrumbs:

```dart
/// AppBar with built-in breadcrumb navigation.
/// Use for screens with deep navigation paths.
class BreadcrumbsAppBar extends AppBarPreferredSizePreferredSize {
  const BreadcrumbsAppBar({
    super.key,
    required this.breadcrumbs,
    super.title,
    super.actions,
    this.separator = ' > ',
    super.backgroundColor,
    super.foregroundColor,
  });

  final List<BreadcrumbItem> breadcrumbs;
  final String separator;

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (breadcrumbs.isNotEmpty)
            BreadcrumbBar(segments: breadcrumbs, separator: separator),
          const SizedBox(height: 4),
          super.title ?? const SizedBox.shrink(),
        ],
      ),
      actions: super.actions,
    );
  }
}
```

## Integration Guide by Screen

### 1. PropertyDetailScreen
```dart
// In build()
appBar: BreadcrumbsAppBar(
  breadcrumbs: [
    BreadcrumbItem(label: 'Properties', onTap: () => context.go('/properties')),
    BreadcrumbItem(label: property.propertyName, isCurrent: true),
  ],
  title: Text(property.propertyName),
)
```

### 2. PropertyFormScreen (Edit mode)
```dart
appBar: BreadcrumbsAppBar(
  breadcrumbs: [
    BreadcrumbItem(label: 'Properties', onTap: () => context.go('/properties')),
    BreadcrumbItem(label: property.propertyName, onTap: () => context.go(AppRoutes.property(property.propertyId))),
    BreadcrumbItem(label: 'Edit', isCurrent: true),
  ],
  title: const Text('Edit property'),
)
```

### 3. PropertyFormScreen (New mode)
```dart
appBar: BreadcrumbsAppBar(
  breadcrumbs: [
    BreadcrumbItem(label: 'Properties', onTap: () => context.go('/properties')),
    BreadcrumbItem(label: 'New Property', isCurrent: true),
  ],
  title: const Text('New Property'),
)
```

### 4. TenantOnboardingScreen
```dart
appBar: BreadcrumbsAppBar(
  breadcrumbs: [
    BreadcrumbItem(label: 'Properties', onTap: () => context.go('/properties')),
    BreadcrumbItem(label: property.propertyName, onTap: () => context.go(AppRoutes.property(property.propertyId))),
    BreadcrumbItem(label: 'Add tenant', isCurrent: true),
  ],
  title: const Text('Add tenant'),
)
```

### 5. TenantEditScreen
```dart
appBar: BreadcrumbsAppBar(
  breadcrumbs: [
    BreadcrumbItem(label: 'Properties', onTap: () => context.go('/properties')),
    BreadcrumbItem(label: property.propertyName, onTap: () => context.go(AppRoutes.property(property.propertyId))),
    BreadcrumbItem(label: tenant.name, isCurrent: true),
  ],
  title: const Text('Edit tenant'),
)
```

### 6. TenantExitWizardScreen
```dart
appBar: BreadcrumbsAppBar(
  breadcrumbs: [
    BreadcrumbItem(label: 'Properties', onTap: () => context.go('/properties')),
    BreadcrumbItem(label: property.propertyName, onTap: () => context.go(AppRoutes.property(property.propertyId))),
    BreadcrumbItem(label: tenant.name, onTap: () => context.go(AppRoutes.editTenant(property.propertyId, tenant.tenantId))),
    BreadcrumbItem(label: 'Exit (step ${_step + 1}/4)', isCurrent: true),
  ],
  title: const Text('Tenant exit'),
)
```

### 7. TenantRentHistoryScreen
```dart
appBar: BreadcrumbsAppBar(
  breadcrumbs: [
    BreadcrumbItem(label: 'Properties', onTap: () => context.go('/properties')),
    BreadcrumbItem(label: property?.propertyName ?? 'Property', 
        onTap: property != null ? () => context.go(AppRoutes.property(property.propertyId)) : null),
    BreadcrumbItem(label: tenant.name, isCurrent: true),
  ],
  title: const Text('Rent history'),
)
```

## Files Requiring Modification

| File | Changes Required |
|------|-----------------|
| `lib/core/widgets/breadcrumb.dart` | Create new BreadcrumbBar and BreadcrumbItem widgets |
| `lib/presentation/screens/properties/property_detail_screen.dart` | Add BreadcrumbsAppBar |
| `lib/presentation/screens/properties/property_form_screen.dart` | Add BreadcrumbsAppBar with conditional labels |
| `lib/presentation/screens/properties/tenant_onboarding_screen.dart` | Add BreadcrumbsAppBar |
| `lib/presentation/screens/tenants/tenant_exit_wizard_screen.dart` | Add BreadcrumbsAppBar with step indicator |
| `lib/presentation/screens/tenants/tenant_edit_screen.dart` | Add BreadcrumbsAppBar |
| `lib/presentation/screens/tenants/tenant_rent_history_screen.dart` | Add BreadcrumbsAppBar |

## Testing Strategy

1. **Unit Tests** (`test/breadcrumb_test.dart`):
   - Test BreadcrumbBar displays correct number of segments
   - Test tap handling on tappable segments
   - Test segment collapsing for long lists
   - Test accessibility semantics

2. **Widget Tests**:
   - Test each screen's breadcrumb displays correct path
   - Test navigation through breadcrumb taps
   - Test breadcrumb visibility on different screen sizes

3. **Integration Tests**:
   - End-to-end navigation through breadcrumbs
   - Verify breadcrumb state matches router state

## Accessibility Considerations

1. **Semantics**: Each breadcrumb should have proper semantic labels
2. **Contrast**: Ensure text meets WCAG contrast requirements
3. **Tap Targets**: Minimum 48x48dp touch targets
4. **Screen Reader**: Announce "current page" for last segment

## Future Enhancements

1. **Adaptive Display**: Show full breadcrumbs on web, simplified on mobile
2. **URL-based**: Generate breadcrumbs from current path
3. **Internationalized**: Support for multi-language labels
4. **Analytics**: Track breadcrumb navigation patterns
