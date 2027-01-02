import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentledger/data/repositories/recurring_template_repository.dart';
import 'package:rentledger/data/repositories/offline_mutation_queue.dart';
import 'package:rentledger/domain/models/enums.dart';
import 'package:rentledger/domain/models/recurring_transaction_template.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeFirebaseFirestore mockFirestore;
  late FirestoreRecurringTemplateRepository repository;
  late String testUid;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await SharedPreferences.getInstance();
    mockFirestore = FakeFirebaseFirestore();
    repository = FirestoreRecurringTemplateRepository(
      firestore: mockFirestore,
      mutationQueue: OfflineMutationQueue(
        firestore: mockFirestore,
        preferences: preferences,
      ),
    );
    testUid = 'u1';
  });

  RecurringTransactionTemplate makeTemplate({
    String? id,
    String? ownerId,
    String? propertyId,
    String? tenantId,
    TransactionType? type,
    TransactionCategory? category,
    double? amount,
    TransactionFrequency? frequency,
    DateTime? startDate,
    DateTime? nextRunDate,
    bool? active,
  }) =>
      RecurringTransactionTemplate(
        id: id ?? 'template-1',
        ownerId: ownerId ?? testUid,
        propertyId: propertyId,
        tenantId: tenantId,
        type: type ?? TransactionType.RENT_PAYMENT,
        category: category ?? TransactionCategory.INCOME,
        amount: amount ?? 15000.00,
        frequency: frequency ?? TransactionFrequency.MONTHLY,
        startDate: startDate ?? DateTime(2026, 1, 1),
        nextRunDate: nextRunDate,
        active: active ?? true,
      );

  Future<void> seedTemplate(RecurringTransactionTemplate template) async {
    final path = 'users/$testUid/recurring_templates/${template.id}';
    await mockFirestore.doc(path).set(template.toJson());
  }

  group('createTemplate', () {
    test('creates a template and returns its ID', () async {
      final template = makeTemplate(id: 'template-1');
      
      final id = await repository.createTemplate(testUid, template);
      
      expect(id, isNotEmpty);
      final stored = await mockFirestore.doc('users/$testUid/recurring_templates/$id').get();
      expect(stored.exists, true);
      final data = stored.data()!;
      expect(data['id'], id);
      expect(data['ownerId'], testUid);
      expect(data['type'], TransactionType.RENT_PAYMENT.name);
      expect(data['amount'], 15000.00);
      expect(data['active'], true);
    });

    test('creates template with optional propertyId and tenantId', () async {
      final template = makeTemplate(
        propertyId: 'prop-1',
        tenantId: 'tenant-1',
      );
      
      final id = await repository.createTemplate(testUid, template);
      
      final stored = await mockFirestore.doc('users/$testUid/recurring_templates/$id').get();
      final data = stored.data()!;
      expect(data['propertyId'], 'prop-1');
      expect(data['tenantId'], 'tenant-1');
    });

    test('creates template with QUARTERLY frequency', () async {
      final template = makeTemplate(
        frequency: TransactionFrequency.QUARTERLY,
      );
      
      final id = await repository.createTemplate(testUid, template);
      
      final stored = await mockFirestore.doc('users/$testUid/recurring_templates/$id').get();
      final data = stored.data()!;
      expect(data['frequency'], TransactionFrequency.QUARTERLY.name);
    });
  });

  group('getTemplate', () {
    test('returns template when it exists', () async {
      final template = makeTemplate(id: 'existing-template');
      await seedTemplate(template);
      
      final result = await repository.getTemplate(testUid, 'existing-template');
      
      expect(result, isNotNull);
      expect(result!.id, 'existing-template');
      expect(result.ownerId, testUid);
      expect(result.amount, 15000.00);
      expect(result.frequency, TransactionFrequency.MONTHLY);
    });

    test('returns null when template does not exist', () async {
      final result = await repository.getTemplate(testUid, 'non-existent');
      
      expect(result, isNull);
    });
  });

  group('updateTemplate', () {
    test('updates template fields', () async {
      final template = makeTemplate(id: 'update-test');
      await seedTemplate(template);
      
      final updated = template.copyWith(
        amount: 16000.00,
        active: false,
        nextRunDate: DateTime(2026, 3, 1),
      );
      await repository.updateTemplate(testUid, updated);
      
      final stored = await mockFirestore.doc('users/$testUid/recurring_templates/update-test').get();
      final data = stored.data()!;
      expect(data['amount'], 16000.00);
      expect(data['active'], false);
      expect(data['nextRunDate'], isNotNull);
    });
  });

  group('updateNextRunDate', () {
    test('updates only nextRunDate', () async {
      final template = makeTemplate(id: 'next-run-test');
      await seedTemplate(template);
      
      await repository.updateNextRunDate(
        testUid,
        'next-run-test',
        DateTime(2026, 4, 1),
      );
      
      final stored = await mockFirestore.doc('users/$testUid/recurring_templates/next-run-test').get();
      final data = stored.data()!;
      expect(data['nextRunDate'], isNotNull);
    });
  });

  group('setActive', () {
    test('sets template active to false', () async {
      final template = makeTemplate(id: 'active-test', active: true);
      await seedTemplate(template);
      
      await repository.setActive(testUid, 'active-test', false);
      
      final stored = await mockFirestore.doc('users/$testUid/recurring_templates/active-test').get();
      final data = stored.data()!;
      expect(data['active'], false);
    });

    test('sets template active to true', () async {
      final template = makeTemplate(id: 'active-test2', active: false);
      await seedTemplate(template);
      
      await repository.setActive(testUid, 'active-test2', true);
      
      final stored = await mockFirestore.doc('users/$testUid/recurring_templates/active-test2').get();
      final data = stored.data()!;
      expect(data['active'], true);
    });
  });

  group('deleteTemplate', () {
    test('deletes the template', () async {
      final template = makeTemplate(id: 'delete-test');
      await seedTemplate(template);
      
      await repository.deleteTemplate(testUid, 'delete-test');
      
      final stored = await mockFirestore.doc('users/$testUid/recurring_templates/delete-test').get();
      expect(stored.exists, false);
    });
  });

  group('watchTemplates', () {
    test('streams all templates for user', () async {
      await seedTemplate(makeTemplate(id: 'watch-1', amount: 1000, startDate: DateTime(2026, 1, 1)));
      await seedTemplate(makeTemplate(id: 'watch-2', amount: 2000, startDate: DateTime(2026, 2, 1)));
      await seedTemplate(makeTemplate(id: 'watch-3', amount: 3000, startDate: DateTime(2026, 3, 1)));
      
      final stream = repository.watchTemplates(testUid);
      final templates = await stream.first;
      
      expect(templates.length, 3);
      expect(templates.map((t) => t.amount).toList(), [3000, 2000, 1000]); // descending by startDate
    });

    test('filters by activeOnly=true', () async {
      await seedTemplate(makeTemplate(id: 'active-1', active: true, amount: 1000));
      await seedTemplate(makeTemplate(id: 'inactive-1', active: false, amount: 2000));
      await seedTemplate(makeTemplate(id: 'active-2', active: true, amount: 3000));
      
      final stream = repository.watchTemplates(testUid, activeOnly: true);
      final templates = await stream.first;
      
      expect(templates.length, 2);
      expect(templates.every((t) => t.active), true);
    });
  });

  group('watchTemplatesForProperty', () {
    test('streams templates for a specific property', () async {
      await seedTemplate(makeTemplate(id: 'prop-1-a', propertyId: 'prop-1', amount: 1000, startDate: DateTime(2026, 1, 1)));
      await seedTemplate(makeTemplate(id: 'prop-1-b', propertyId: 'prop-1', amount: 2000, startDate: DateTime(2026, 2, 1)));
      await seedTemplate(makeTemplate(id: 'prop-2-a', propertyId: 'prop-2', amount: 3000));
      
      final stream = repository.watchTemplatesForProperty(testUid, 'prop-1');
      final templates = await stream.first;
      
      expect(templates.length, 2);
      expect(templates.every((t) => t.propertyId == 'prop-1'), true);
    });

    test('filters by activeOnly=true', () async {
      await seedTemplate(makeTemplate(id: 'p1-active', propertyId: 'p1', active: true));
      await seedTemplate(makeTemplate(id: 'p1-inactive', propertyId: 'p1', active: false));
      
      final stream = repository.watchTemplatesForProperty(testUid, 'p1', activeOnly: true);
      final templates = await stream.first;
      
      expect(templates.length, 1);
      expect(templates.first.active, true);
    });
  });

  group('watchTemplatesForTenant', () {
    test('streams templates for a specific tenant', () async {
      await seedTemplate(makeTemplate(id: 'tenant-1-a', tenantId: 'tenant-1', amount: 1000, startDate: DateTime(2026, 1, 1)));
      await seedTemplate(makeTemplate(id: 'tenant-1-b', tenantId: 'tenant-1', amount: 2000, startDate: DateTime(2026, 2, 1)));
      await seedTemplate(makeTemplate(id: 'tenant-2-a', tenantId: 'tenant-2', amount: 3000));
      
      final stream = repository.watchTemplatesForTenant(testUid, 'tenant-1');
      final templates = await stream.first;
      
      expect(templates.length, 2);
      expect(templates.every((t) => t.tenantId == 'tenant-1'), true);
    });

    test('filters by activeOnly=true', () async {
      await seedTemplate(makeTemplate(id: 't1-active', tenantId: 't1', active: true));
      await seedTemplate(makeTemplate(id: 't1-inactive', tenantId: 't1', active: false));
      
      final stream = repository.watchTemplatesForTenant(testUid, 't1', activeOnly: true);
      final templates = await stream.first;
      
      expect(templates.length, 1);
      expect(templates.first.active, true);
    });
  });
}
