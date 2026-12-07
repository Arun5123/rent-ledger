import { initializeTestEnvironment, RulesTestEnvironment } from "@firebase/rules-unit-testing";
import { readFileSync } from "fs";
import { resolve } from "path";

describe("Firestore Security Rules - Validation", () => {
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

  describe("Transaction Amount Validation", () => {
    it("allows realistic transaction amounts", async () => {
      const user = testEnv.authenticatedContext("user-123");
      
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

      const txnRef = user.firestore().collection("users/user-123/properties/prop-1/transactions").doc("txn-1");
      
      // Valid transaction with realistic amount
      await expect(
        txnRef.set({
          transactionId: "txn-1",
          propertyId: "prop-1",
          ownerId: "user-123",
          type: "RENT_PAYMENT",
          category: "INCOME",
          amount: 50000,
          paymentMethod: "UPI",
          billingPeriod: "2024-01",
          recordedAt: new Date(),
          createdBy: "user-123",
          createdAt: new Date(),
        })
      ).resolves.toBeUndefined();
    });

    it("denies transactions with excessive amounts (over 10 billion)", async () => {
      const user = testEnv.authenticatedContext("user-123");
      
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

      const txnRef = user.firestore().collection("users/user-123/properties/prop-1/transactions").doc("txn-1");
      
      // Attempt to store an unrealistic amount
      await expect(
        txnRef.set({
          transactionId: "txn-1",
          propertyId: "prop-1",
          ownerId: "user-123",
          type: "RENT_PAYMENT",
          category: "INCOME",
          amount: 10000000001, // Just over the limit
          paymentMethod: "UPI",
          billingPeriod: "2024-01",
          recordedAt: new Date(),
          createdBy: "user-123",
          createdAt: new Date(),
        })
      ).rejects.toThrow();
    });

    it("denies transactions with zero or negative amounts", async () => {
      const user = testEnv.authenticatedContext("user-123");
      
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

      const txnRef = user.firestore().collection("users/user-123/properties/prop-1/transactions").doc("txn-1");
      
      await expect(
        txnRef.set({
          transactionId: "txn-1",
          propertyId: "prop-1",
          ownerId: "user-123",
          type: "RENT_PAYMENT",
          category: "INCOME",
          amount: 0,
          paymentMethod: "UPI",
          billingPeriod: "2024-01",
          recordedAt: new Date(),
          createdBy: "user-123",
          createdAt: new Date(),
        })
      ).rejects.toThrow();
    });
  });

  describe("Tenant Advance Deposit Validation", () => {
    it("allows realistic advance deposit amounts", async () => {
      const user = testEnv.authenticatedContext("user-123");
      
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

      const tenantRef = user.firestore().collection("users/user-123/properties/prop-1/tenants").doc("tenant-1");
      
      await expect(
        tenantRef.set({
          tenantId: "tenant-1",
          propertyId: "prop-1",
          ownerId: "user-123",
          name: "Test Tenant",
          phone: "9876543210",
          advanceDepositAmount: 30000,
          leaseStartDate: new Date("2024-01-01"),
          status: "ACTIVE",
          createdAt: new Date(),
          updatedAt: new Date(),
        })
      ).resolves.toBeUndefined();
    });

    it("denies excessive advance deposit amounts (over 10 billion)", async () => {
      const user = testEnv.authenticatedContext("user-123");
      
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

      const tenantRef = user.firestore().collection("users/user-123/properties/prop-1/tenants").doc("tenant-1");
      
      await expect(
        tenantRef.set({
          tenantId: "tenant-1",
          propertyId: "prop-1",
          ownerId: "user-123",
          name: "Test Tenant",
          phone: "9876543210",
          advanceDepositAmount: 10000000001, // Just over the limit
          leaseStartDate: new Date("2024-01-01"),
          status: "ACTIVE",
          createdAt: new Date(),
          updatedAt: new Date(),
        })
      ).rejects.toThrow();
    });
  });

  describe("Property Financial Fields Validation", () => {
    it("allows reasonable rent and maintenance amounts", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const propRef = user.firestore().collection("users/user-123/properties").doc("prop-1");
      
      await expect(
        propRef.set({
          propertyId: "prop-1",
          propertyName: "Test Property",
          address: "123 Test St",
          city: "Mumbai",
          type: "APARTMENT",
          currentStatus: "OCCUPIED",
          baseRent: 100000,
          baseMaintenance: 10000,
          electricityBillingType: "SUB_METER",
          currentEbMeterReading: 100,
          ratePerUnit: 5,
          fixedEbAmount: 0,
          photos: ["https://example.com/photo.jpg"],
          isArchived: false,
          createdAt: new Date(),
          updatedAt: new Date(),
        })
      ).resolves.toBeUndefined();
    });

    it("denies property with excessive baseRent (over 10 billion)", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const propRef = user.firestore().collection("users/user-123/properties").doc("prop-1");
      
      await expect(
        propRef.set({
          propertyId: "prop-1",
          propertyName: "Test Property",
          address: "123 Test St",
          city: "Mumbai",
          type: "APARTMENT",
          currentStatus: "OCCUPIED",
          baseRent: 10000000001, // Over the limit
          baseMaintenance: 1000,
          electricityBillingType: "SUB_METER",
          currentEbMeterReading: 100,
          ratePerUnit: 5,
          fixedEbAmount: 0,
          photos: [],
          isArchived: false,
          createdAt: new Date(),
          updatedAt: new Date(),
        })
      ).rejects.toThrow();
    });

    it("denies property with negative rent", async () => {
      const user = testEnv.authenticatedContext("user-123");
      const propRef = user.firestore().collection("users/user-123/properties").doc("prop-1");
      
      await expect(
        propRef.set({
          propertyId: "prop-1",
          propertyName: "Test Property",
          address: "123 Test St",
          city: "Mumbai",
          type: "APARTMENT",
          currentStatus: "OCCUPIED",
          baseRent: -100,
          baseMaintenance: 1000,
          electricityBillingType: "SUB_METER",
          currentEbMeterReading: 100,
          ratePerUnit: 5,
          fixedEbAmount: 0,
          photos: [],
          isArchived: false,
          createdAt: new Date(),
          updatedAt: new Date(),
        })
      ).rejects.toThrow();
    });
  });

  describe("Transaction ebDetails Validation", () => {
    it("allows valid ebDetails with meter photos", async () => {
      const user = testEnv.authenticatedContext("user-123");
      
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

      const txnRef = user.firestore().collection("users/user-123/properties/prop-1/transactions").doc("txn-1");
      
      await expect(
        txnRef.set({
          transactionId: "txn-1",
          propertyId: "prop-1",
          ownerId: "user-123",
          type: "EB_BILL",
          category: "INCOME",
          amount: 500,
          paymentMethod: "CASH",
          billingPeriod: "2024-01",
          recordedAt: new Date(),
          createdBy: "user-123",
          createdAt: new Date(),
          ebDetails: {
            previousReading: 100,
            currentReading: 150,
            unitsConsumed: 50,
            unitRate: 10,
            amount: 500,
            meterPhotoUrl: "https://example.com/meter.jpg",
          },
        })
      ).resolves.toBeUndefined();
    });

    it("denies ebDetails with negative values", async () => {
      const user = testEnv.authenticatedContext("user-123");
      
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

      const txnRef = user.firestore().collection("users/user-123/properties/prop-1/transactions").doc("txn-1");
      
      await expect(
        txnRef.set({
          transactionId: "txn-1",
          propertyId: "prop-1",
          ownerId: "user-123",
          type: "EB_BILL",
          category: "INCOME",
          amount: 500,
          paymentMethod: "CASH",
          billingPeriod: "2024-01",
          recordedAt: new Date(),
          createdBy: "user-123",
          createdAt: new Date(),
          ebDetails: {
            previousReading: -10, // Invalid: negative
            currentReading: 150,
            unitsConsumed: 50,
            unitRate: 10,
            amount: 500,
          },
        })
      ).rejects.toThrow();
    });

    it("denies ebDetails with non-URL meterPhotoUrl", async () => {
      const user = testEnv.authenticatedContext("user-123");
      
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

      const txnRef = user.firestore().collection("users/user-123/properties/prop-1/transactions").doc("txn-1");
      
      await expect(
        txnRef.set({
          transactionId: "txn-1",
          propertyId: "prop-1",
          ownerId: "user-123",
          type: "EB_BILL",
          category: "INCOME",
          amount: 500,
          paymentMethod: "CASH",
          billingPeriod: "2024-01",
          recordedAt: new Date(),
          createdBy: "user-123",
          createdAt: new Date(),
          ebDetails: {
            previousReading: 100,
            currentReading: 150,
            unitsConsumed: 50,
            unitRate: 10,
            amount: 500,
            meterPhotoUrl: "not-a-url", // Invalid: not a URL
          },
        })
      ).rejects.toThrow();
    });

    it("denies ebDetails with missing required fields", async () => {
      const user = testEnv.authenticatedContext("user-123");
      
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

      const txnRef = user.firestore().collection("users/user-123/properties/prop-1/transactions").doc("txn-1");
      
      // ebDetails missing amount field
      await expect(
        txnRef.set({
          transactionId: "txn-1",
          propertyId: "prop-1",
          ownerId: "user-123",
          type: "EB_BILL",
          category: "INCOME",
          amount: 500,
          paymentMethod: "CASH",
          billingPeriod: "2024-01",
          recordedAt: new Date(),
          createdBy: "user-123",
          createdAt: new Date(),
          ebDetails: {
            previousReading: 100,
            currentReading: 150,
            unitsConsumed: 50,
            unitRate: 10,
            // amount is missing - invalid
          },
        })
      ).rejects.toThrow();
    });
  });
});
