TASKS:

- [developer] Add unit tests for `recordSecurityDepositRefund` edge cases in tenant_repository_impl.dart - Test null transactionRef, empty string, and accumulation across multiple refunds (references existing test pattern in tenant_repository_refund_test.dart)
- [developer] Fix compile error in security deposit refund and run end-to-end refund audit - Verify the transaction creation and exit details update logic works correctly with the offline mutation queue
- [tester] Complete tenant-exit PDF integration tests for settlement PDF generation - Add integration tests that verify PDF generation with exit settlement data including refund information
- [developer] Migrate remaining UI attachment upload flows to the new offline-queue API - Move attachment uploads from direct Cloudinary calls to the OfflineAttachmentStore + OfflineMutationQueue pattern
- [devops] Verify firestore.indexes.json deployment; add indexes for tenantId+billingPeriod+type and export_jobs queries - Ensure all required composite indexes exist for queries used in tenant and transaction retrieval
- [developer] Move MonthlyLedger rollup to a Cloud Function with idempotency and rollback handling - Extract the monthly ledger calculation logic from the presentation layer to a Cloud Function with proper idempotency keys
- [security] Verify Firestore security rules and composite indexes deployed - Review and update firestore.rules and firestore_new.rules for proper data access control and ensure indexes in firestore.indexes.json are deployed
- [test] Add tests for ledger rollup Cloud Functions - Add unit tests for the monthly ledger rollup Cloud Function with various edge cases (empty ledger, partial months, etc.)
