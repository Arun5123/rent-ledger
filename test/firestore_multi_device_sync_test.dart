import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final emulatorHost = Platform.environment['FIRESTORE_EMULATOR_HOST'];

  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'writes from one Firestore client reach another client',
    () async {
      final options = FirebaseOptions(
        apiKey: 'fake-api-key',
        appId: '1:1234567890:ios:1234567890abcdef',
        messagingSenderId: '1234567890',
        projectId: 'rent-ledger-sync-test',
      );
      final appA = await Firebase.initializeApp(
        name: 'sync-device-a',
        options: options,
      );
      final appB = await Firebase.initializeApp(
        name: 'sync-device-b',
        options: options,
      );
      final deviceA = FirebaseFirestore.instanceFor(app: appA);
      final deviceB = FirebaseFirestore.instanceFor(app: appB);
      final separator = emulatorHost!.lastIndexOf(':');
      final host = emulatorHost.substring(0, separator);
      final port = int.parse(emulatorHost.substring(separator + 1));
      deviceA.useFirestoreEmulator(host, port);
      deviceB.useFirestoreEmulator(host, port);

      final reference = deviceA
          .collection('sync_test')
          .doc('multi_device_${DateTime.now().microsecondsSinceEpoch}');
      final received = deviceB
          .collection('sync_test')
          .doc(reference.id)
          .snapshots()
          .firstWhere((snapshot) => snapshot.exists)
          .timeout(const Duration(seconds: 10));

      await reference.set({'source': 'device-a', 'revision': 1});
      final snapshot = await received;
      expect(snapshot.data(), {'source': 'device-a', 'revision': 1});

      await reference.delete();
      await deviceA.terminate();
      await deviceB.terminate();
      await appA.delete();
      await appB.delete();
    },
    skip: emulatorHost == null
        ? 'Set FIRESTORE_EMULATOR_HOST to run emulator sync tests.'
        : false,
  );
}
