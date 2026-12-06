import { initializeTestEnvironment, RulesTestEnvironment, RulesTestContext } from "@firebase/rules-unit-testing";
import { readFileSync } from "fs";
import { resolve } from "path";

describe("Firestore Security Rules", () => {
  let testEnv: RulesTestEnvironment;
  const projectId = "test-project";

  beforeAll(async () => {
    testEnv = await initializeTestEnvironment({
      projectId,
      firestore: {
        rules: readFileSync(
          resolve(__dirname, "../../firestore.rules"),
          "utf8"
        ),
      },
    });
  });

  afterAll(async () => {
    await testEnv.cleanup();
  });

  beforeEach(async () => {
    await testEnv.clearFirestore();
  });

  describe("User documents", () => {
    it("allows user to read own document", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const userRef = testEnv.firestore().collection("users").doc("user-123");

      await testEnv.withSecurityRulesDisabled(async (context) => {
        await context.firestore().collection("users").doc("user-123").set({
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

      await expect(user.get(userRef)).resolves.toBeDefined();
    });

    it("denies user to read another user's document", async () => {
      const user1 = testEnv.authenticatedContext("user-123");
      const user2 = testEnv.authenticatedContext("user-456");
      const user1Ref = testEnv.firestore().collection("users").doc("user-123");

      await testEnv.withSecurityRulesDisabled(async (context) => {
        await context.firestore().collection("users").doc("user-123").set({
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

      await expect(user2.get(user1Ref)).rejects.toThrow();
    });
  });

  describe("Properties", () => {
    it("allows owner to read own properties", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const propRef = user.firestore().collection("properties").doc("prop-1");

      await testEnv.withSecurityRulesDisabled(async (context) => {
        await context.firestore().collection("users/user-123/properties").doc("prop-1").set({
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

      await expect(user.get(propRef)).resolves.toBeDefined();
    });
  });

  describe("Transactions", () => {
    it("allows owner to create valid transaction", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const txnRef = user.firestore().collection("properties/prop-1/transactions").doc("txn-1");

      await testEnv.withSecurityRulesDisabled(async (context) => {
        await context.firestore().collection("users/user-123/properties").doc("prop-1").set({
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
        user.set(txnRef, {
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
      ).resolves.toBeDefined();
    });
  });

  describe("Monthly Ledgers", () => {
    it("allows owner to read monthly ledger", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const ledgerRef = user.firestore().collection("monthly_ledgers").doc("2024-01");

      await testEnv.withSecurityRulesDisabled(async (context) => {
        await context.firestore().collection("users/user-123/monthly_ledgers").doc("2024-01").set({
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
        });
      });

      await expect(user.get(ledgerRef)).resolves.toBeDefined();
    });
  });
});
