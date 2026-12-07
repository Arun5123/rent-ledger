import { initializeTestEnvironment, RulesTestEnvironment } from "@firebase/rules-unit-testing";
import { readFileSync } from "fs";
import { resolve } from "path";
import * as firebase from "firebase/compat/app";
import "firebase/compat/firestore";

describe("Firestore Security Rules", () => {
  let testEnv: RulesTestEnvironment;
  const projectId = "test-project";

  beforeAll(async () => {
    testEnv = await initializeTestEnvironment({
      projectId,
      firestore: {
        rules: readFileSync(
          resolve(__dirname, "../firestore.rules"),
          "utf8"
        ),
      },
    });
  });

  afterAll(async () => {
    if (testEnv) {
      await testEnv.cleanup();
    }
  });

  beforeEach(async () => {
    if (testEnv) {
      await testEnv.clearFirestore();
    }
  });

  describe("User documents", () => {
    it("allows user to read own document", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const db = user.firestore();
      const userRef = db.collection("users").doc("user-123");

      await testEnv.withSecurityRulesDisabled(async (context) => {
        const cdb = context.firestore();
        await cdb.collection("users").doc("user-123").set({
          uid: "user-123",
          name: "Test User",
          currency: "INR",
          defaultRatePerUnit: 5,
          notificationsEnabled: true,
          rentReminderDay: 5,
          onboardingComplete: true,
          createdAt: new Date(),
          updatedAt: new Date(),
        });
      });

      const snap = await userRef.get();
      expect(snap.exists).toBe(true);
    });

    it("denies user to read another user's document", async () => {
      const user1 = testEnv.authenticatedContext("user-123");
      const user2 = testEnv.authenticatedContext("user-456");

      await testEnv.withSecurityRulesDisabled(async (context) => {
        const cdb = context.firestore();
        await cdb.collection("users").doc("user-123").set({
          uid: "user-123",
          name: "Test User",
          currency: "INR",
          defaultRatePerUnit: 5,
          notificationsEnabled: true,
          rentReminderDay: 5,
          onboardingComplete: true,
          createdAt: new Date(),
          updatedAt: new Date(),
        });
      });

      await expect(user2.firestore().collection("users").doc("user-123").get()).rejects.toThrow();
    });
  });

  describe("Properties", () => {
    it("allows owner to read own properties", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const db = user.firestore();
      const propRef = db.collection("users/user-123/properties").doc("prop-1");

      await testEnv.withSecurityRulesDisabled(async (context) => {
        const cdb = context.firestore();
        await cdb.collection("users/user-123/properties").doc("prop-1").set({
          propertyId: "prop-1",
          propertyName: "Test Property",
          address: "123 Test St",
          city: "Mumbai",
          type: "APARTMENT",
          currentStatus: "OCCUPIED",
          baseRent: 10000,
          baseMaintenance: 1000,
          electricityBillingType: "SUB_METER",
          currentEbMeterReading: 100,
          ratePerUnit: 5,
          fixedEbAmount: 0,
          photos: [],
          isArchived: false,
          createdAt: new Date(),
          updatedAt: new Date(),
        });
      });

      const snap = await propRef.get();
      expect(snap.exists).toBe(true);
    });
  });

  describe("Transactions", () => {
    it("allows owner to create valid transaction", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const db = user.firestore();
      const txnRef = db.collection("users/user-123/properties/prop-1/transactions").doc("txn-1");

      await testEnv.withSecurityRulesDisabled(async (context) => {
        const cdb = context.firestore();
        await cdb.collection("users/user-123/properties").doc("prop-1").set({
          propertyId: "prop-1",
          propertyName: "Test Property",
          address: "123 Test St",
          city: "Mumbai",
          type: "APARTMENT",
          currentStatus: "OCCUPIED",
          baseRent: 10000,
          baseMaintenance: 1000,
          electricityBillingType: "SUB_METER",
          currentEbMeterReading: 100,
          ratePerUnit: 5,
          fixedEbAmount: 0,
          photos: [],
          isArchived: false,
          createdAt: new Date(),
          updatedAt: new Date(),
        });
      });

      await expect(
        txnRef.set({
          transactionId: "txn-1",
          propertyId: "prop-1",
          ownerId: "user-123",
          type: "RENT_PAYMENT",
          category: "INCOME",
          amount: 10000,
          paymentMethod: "UPI",
          billingPeriod: "2024-01",
          recordedAt: new Date(),
          createdBy: "user-123",
          createdAt: new Date(),
        })
      ).resolves.toBeUndefined();
    });

    it.each(["ADVANCE_DEPOSIT", "NOTICE_GIVEN"])(
      "allows owner to create a %s transaction",
      async (type) => {
        const user = testEnv.authenticatedContext("user-123");
        const txnRef = user.firestore()
          .collection("users/user-123/properties/prop-1/transactions")
          .doc(type.toLowerCase());

        await expect(
          txnRef.set({
            transactionId: type.toLowerCase(),
            propertyId: "prop-1",
            ownerId: "user-123",
            type,
            category: "INCOME",
            amount: 10000,
            paymentMethod: "UPI",
            billingPeriod: "2024-01",
            recordedAt: new Date(),
            createdBy: "user-123",
            createdAt: new Date(),
          })
        ).resolves.toBeUndefined();
      }
    );

    it("denies an unknown transaction type", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const txnRef = user.firestore()
        .collection("users/user-123/properties/prop-1/transactions")
        .doc("unknown-type");

      await expect(
        txnRef.set({
          transactionId: "unknown-type",
          propertyId: "prop-1",
          ownerId: "user-123",
          type: "UNSUPPORTED_TYPE",
          category: "INCOME",
          amount: 10000,
          paymentMethod: "UPI",
          billingPeriod: "2024-01",
          recordedAt: new Date(),
          createdBy: "user-123",
          createdAt: new Date(),
        })
      ).rejects.toThrow();
    });

    it("allows a reversal only when it matches an existing ordinary transaction", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const db = user.firestore();
      const original = db.collection("users/user-123/properties/prop-1/transactions").doc("original");
      const reversal = db.collection("users/user-123/properties/prop-1/transactions").doc("reversal");
      const originalData = {
        transactionId: "original",
        propertyId: "prop-1",
        ownerId: "user-123",
        type: "RENT_PAYMENT",
        category: "INCOME",
        amount: 10000,
        paymentMethod: "UPI",
        billingPeriod: "2024-01",
        recordedAt: new Date(),
        createdBy: "user-123",
        createdAt: new Date(),
      };
      await original.set(originalData);

      await expect(reversal.set({
        ...originalData,
        transactionId: "reversal",
        isReversal: true,
        reversesTransactionId: "original",
        reversalReason: "deleted",
        createdAt: new Date(),
      })).resolves.toBeUndefined();
    });

    it("denies a forged reversal and direct mutation of an existing transaction", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const db = user.firestore();
      const original = db.collection("users/user-123/properties/prop-1/transactions").doc("original");
      await original.set({
        transactionId: "original",
        propertyId: "prop-1",
        ownerId: "user-123",
        type: "RENT_PAYMENT",
        category: "INCOME",
        amount: 10000,
        paymentMethod: "UPI",
        billingPeriod: "2024-01",
        recordedAt: new Date(),
        createdBy: "user-123",
        createdAt: new Date(),
      });

      await expect(db.collection("users/user-123/properties/prop-1/transactions").doc("forged").set({
        transactionId: "forged",
        propertyId: "prop-1",
        ownerId: "user-123",
        type: "RENT_PAYMENT",
        category: "INCOME",
        amount: 1,
        paymentMethod: "UPI",
        billingPeriod: "2024-01",
        recordedAt: new Date(),
        createdBy: "user-123",
        createdAt: new Date(),
        isReversal: true,
        reversesTransactionId: "original",
        reversalReason: "deleted",
      })).rejects.toThrow();

      await expect(original.update({ amount: 1 })).rejects.toThrow();
      await expect(original.delete()).rejects.toThrow();
    });
  });

  describe("Monthly Ledgers", () => {
    const ledgerData = {
      period: "2024-01",
      year: 2024,
      month: 1,
      totalRentCollected: 10000,
      totalMaintenanceCollected: 1000,
      totalEbCollected: 500,
      totalOtherIncome: 0,
      totalExpensesIncurred: 0,
      pendingDues: 0,
      pendingTenantCount: 0,
      propertyBreakdown: {},
      transactionCount: 1,
      updatedAt: new Date(),
    };

    it("allows owner to read monthly ledger", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const db = user.firestore();
      const ledgerRef = db.collection("users/user-123/monthly_ledgers").doc("2024-01");

      await testEnv.withSecurityRulesDisabled(async (context) => {
        const cdb = context.firestore();
        await cdb.collection("users/user-123/monthly_ledgers").doc("2024-01").set(ledgerData);
      });

      const snap = await ledgerRef.get();
      expect(snap.exists).toBe(true);
    });

    it("denies owner create, update, and delete", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const ledgerRef = user.firestore().collection("users/user-123/monthly_ledgers").doc("2024-01");

      await expect(ledgerRef.set(ledgerData)).rejects.toThrow();

      await testEnv.withSecurityRulesDisabled(async (context) => {
        await context.firestore().collection("users/user-123/monthly_ledgers").doc("2024-01").set(ledgerData);
      });

      await expect(ledgerRef.update({ totalRentCollected: 11000 })).rejects.toThrow();
      await expect(ledgerRef.delete()).rejects.toThrow();
    });
  });

  describe("Rollup Logs", () => {
    const logData = {
      executionId: "rollup_123",
      period: "2024-01",
      status: "complete",
      totalUsers: 2,
      successful: 2,
      failed: 0,
      skipped: 0,
      failedUserIds: [],
      messages: ["Completed"],
      startedAt: new Date(),
    };

    it("denies cross-account reads and all client writes", async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await context.firestore().collection("rollup_logs").doc("run-1").set(logData);
      });

      const user1Logs = testEnv.authenticatedContext("user-123").firestore().collection("rollup_logs");
      const user2Logs = testEnv.authenticatedContext("user-456").firestore().collection("rollup_logs");

      await expect(user1Logs.doc("run-1").get()).rejects.toThrow();
      await expect(user2Logs.doc("run-1").get()).rejects.toThrow();
      await expect(user1Logs.get()).rejects.toThrow();

      await expect(user1Logs.doc("run-2").set(logData)).rejects.toThrow();
      await expect(user2Logs.doc("run-1").update({ status: "tampered" })).rejects.toThrow();
      await expect(user1Logs.doc("run-1").delete()).rejects.toThrow();
    });

    it("denies unauthenticated access to rollup_logs", async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await context.firestore().collection("rollup_logs").doc("run-unauth").set(logData);
      });

      const unauthDb = testEnv.unauthenticatedContext().firestore().collection("rollup_logs");
      const userDb = testEnv.authenticatedContext("user-123").firestore().collection("rollup_logs");

      await expect(unauthDb.doc("run-unauth").get()).rejects.toThrow();
      await expect(unauthDb.get()).rejects.toThrow();
      await expect(unauthDb.doc("run-unauth").set(logData)).rejects.toThrow();
      await expect(userDb.doc("run-unauth").update({ status: "tampered" })).rejects.toThrow();
    });

    it("denies cross-account document access by different authenticated users", async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await context.firestore().collection("rollup_logs").doc("cross-account-1").set(logData);
      });

      // Multiple authenticated users should all be denied access
      const contexts = [
        testEnv.authenticatedContext("user-abc"),
        testEnv.authenticatedContext("user-xyz"),
        testEnv.authenticatedContext("user-999")
      ];

      for (const ctx of contexts) {
        const logs = ctx.firestore().collection("rollup_logs");
        await expect(logs.doc("cross-account-1").get()).rejects.toThrow();
        await expect(logs.get()).rejects.toThrow();
      }
    });
  });
});
