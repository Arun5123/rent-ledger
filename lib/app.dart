import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_constants.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'providers/app_providers.dart';
import 'providers/notification_providers.dart';

/// Root widget: wires the router, theme and connectivity banner.
class RentLedgerApp extends ConsumerWidget {
  const RentLedgerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(fcmRegistrationProvider);
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}

class OfflineMutationQueueLifecycle extends ConsumerStatefulWidget {
  const OfflineMutationQueueLifecycle({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<OfflineMutationQueueLifecycle> createState() =>
      _OfflineMutationQueueLifecycleState();
}

class _OfflineMutationQueueLifecycleState
    extends ConsumerState<OfflineMutationQueueLifecycle>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual<AsyncValue<String?>>(authenticatedUidProvider,
        (previous, next) {
      if (!next.hasValue) return;
      if (previous?.valueOrNull == next.valueOrNull) return;
      ref.invalidate(offlineMutationQueueProvider);
      unawaited(ref.read(offlineMutationQueueProvider).flush());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(offlineMutationQueueProvider).flush());
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(offlineMutationQueueProvider);
    return widget.child;
  }
}
