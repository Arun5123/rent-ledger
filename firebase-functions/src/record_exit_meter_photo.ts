import * as functions from 'firebase-functions';
import * as admin from 'firebase-admin';
import { fsPaths, ExitDetails, TenantData } from './types';

/**
 * Callable function to record a meter photo for tenant exit settlement.
 * This updates the tenant's exitDetails with the meterPhotoUrl.
 */
export const recordExitMeterPhoto = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'Must be authenticated to record exit meter photo',
      );
    }

    const db = admin.firestore();
    const { uid } = context.auth;
    const { propertyId, tenantId, meterPhotoUrl } = data;

    if (!propertyId || !tenantId || !meterPhotoUrl) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'Must provide propertyId, tenantId, and meterPhotoUrl',
      );
    }

    if (typeof meterPhotoUrl !== 'string' || !meterPhotoUrl.startsWith('http')) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'meterPhotoUrl must be a valid URL',
      );
    }

    const tenantRef = db.doc(fsPaths.tenant(uid, propertyId, tenantId));

    try {
      const tenantSnap = await tenantRef.get();
      if (!tenantSnap.exists) {
        throw new functions.https.HttpsError(
          'not-found',
          'Tenant not found',
        );
      }

      const tenantData = tenantSnap.data() as TenantData;

      // Authorization check: verify the authenticated user owns this tenant
      if (tenantData.ownerId !== uid) {
        throw new functions.https.HttpsError(
          'permission-denied',
          'You do not have permission to update this tenant',
        );
      }

      const currentExitDetails = tenantData.exitDetails || {
        finalMeterReading: 0,
        previousMeterReading: 0,
      };

      const updatedExitDetails: ExitDetails = {
        ...currentExitDetails,
        meterPhotoUrl,
      };

      await tenantRef.update({
        exitDetails: updatedExitDetails,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      console.log(
        `[ExitMeterPhoto] Recorded meter photo for tenant ${tenantId} in property ${propertyId}`,
      );

      return {
        success: true,
        message: 'Meter photo recorded successfully',
        meterPhotoUrl,
      };
    } catch (error) {
      if (error instanceof functions.https.HttpsError) {
        throw error;
      }
      console.error('[ExitMeterPhoto] Failed to record meter photo:', error);
      throw new functions.https.HttpsError(
        'internal',
        `Failed to record meter photo: ${error}`,
      );
    }
  },
);
