import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final projectRoot = Directory.current.path;

  test('iOS notification background configuration is enabled', () {
    final infoPlist = File('$projectRoot/ios/Runner/Info.plist').readAsStringSync();
    final entitlements =
        File('$projectRoot/ios/Runner/Runner.entitlements').readAsStringSync();
    final project =
        File('$projectRoot/ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();

    expect(infoPlist, contains('<string>remote-notification</string>'));
    expect(entitlements, contains('<key>aps-environment</key>'));
    expect(entitlements, contains(r'<string>$(APS_ENVIRONMENT)</string>'));
    expect(project, contains('Runner.entitlements'));
    expect(project, contains('CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;'));
    expect(project, contains('APS_ENVIRONMENT = development;'));
    expect(project, contains('APS_ENVIRONMENT = production;'));
  });
}
