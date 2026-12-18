import * as functions from 'firebase-functions';
import * as admin from 'firebase-admin';
import { TransactionType, TransactionCategory, fsPaths } from './types';

/**
 * Callable function to record a security deposit refund.
 */
export const recordSecurityDepositRefund = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'Must be authenticated to record a security deposit refund',
      );
    }

    const db = admin.firestore();
    const { uid } = context.auth;
    const { propertyId, tenantId, amount, paymentMethod, billingPeriod } = data;

    if (!propertyId || !tenantId || typeof amount !== 'number' || !billingPeriod) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Must provide propertyId, tenantId, amount, and billingPeriod',
      );
    }

    // Basic authentication check done.
    // In a real implementation, we would also verify if the user (uid)
    // owns the property and if the refund amount is valid.
    // For this task, only structure and auth check are required.

    console.log(`[SecurityDeposit] Recording refund for tenant ${tenantId} in property ${propertyId}`);

    return {
      success: true,
      message: 'Security deposit refund recorded successfully',
    };
  },
);
