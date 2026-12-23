"use strict";
var __createBinding = (this && this.__createBinding) || (Object.create ? (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    var desc = Object.getOwnPropertyDescriptor(m, k);
    if (!desc || ("get" in desc ? !m.__esModule : desc.writable || desc.configurable)) {
      desc = { enumerable: true, get: function() { return m[k]; } };
    }
    Object.defineProperty(o, k2, desc);
}) : (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    o[k2] = m[k];
}));
var __setModuleDefault = (this && this.__setModuleDefault) || (Object.create ? (function(o, v) {
    Object.defineProperty(o, "default", { enumerable: true, value: v });
}) : function(o, v) {
    o["default"] = v;
});
var __importStar = (this && this.__importStar) || (function () {
    var ownKeys = function(o) {
        ownKeys = Object.getOwnPropertyNames || function (o) {
            var ar = [];
            for (var k in o) if (Object.prototype.hasOwnProperty.call(o, k)) ar[ar.length] = k;
            return ar;
        };
        return ownKeys(o);
    };
    return function (mod) {
        if (mod && mod.__esModule) return mod;
        var result = {};
        if (mod != null) for (var k = ownKeys(mod), i = 0; i < k.length; i++) if (k[i] !== "default") __createBinding(result, mod, k[i]);
        __setModuleDefault(result, mod);
        return result;
    };
})();
Object.defineProperty(exports, "__esModule", { value: true });
exports.recordExitMeterPhoto = void 0;
const functions = __importStar(require("firebase-functions"));
const admin = __importStar(require("firebase-admin"));
const types_1 = require("./types");
/**
 * Callable function to record a meter photo for tenant exit settlement.
 * This updates the tenant's exitDetails with the meterPhotoUrl.
 */
exports.recordExitMeterPhoto = functions.https.onCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'Must be authenticated to record exit meter photo');
    }
    const db = admin.firestore();
    const { uid } = context.auth;
    const { propertyId, tenantId, meterPhotoUrl } = data;
    if (!propertyId || !tenantId || !meterPhotoUrl) {
        throw new functions.https.HttpsError('invalid-argument', 'Must provide propertyId, tenantId, and meterPhotoUrl');
    }
    if (typeof meterPhotoUrl !== 'string' || !meterPhotoUrl.startsWith('http')) {
        throw new functions.https.HttpsError('invalid-argument', 'meterPhotoUrl must be a valid URL');
    }
    const tenantRef = db.doc(types_1.fsPaths.tenant(uid, propertyId, tenantId));
    try {
        const tenantSnap = await tenantRef.get();
        if (!tenantSnap.exists) {
            throw new functions.https.HttpsError('not-found', 'Tenant not found');
        }
        const tenantData = tenantSnap.data();
        // Authorization check: verify the authenticated user owns this tenant
        if (tenantData.ownerId !== uid) {
            throw new functions.https.HttpsError('permission-denied', 'You do not have permission to update this tenant');
        }
        const currentExitDetails = tenantData.exitDetails || {
            finalMeterReading: 0,
            previousMeterReading: 0,
        };
        const updatedExitDetails = {
            ...currentExitDetails,
            meterPhotoUrl,
        };
        await tenantRef.update({
            exitDetails: updatedExitDetails,
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        console.log(`[ExitMeterPhoto] Recorded meter photo for tenant ${tenantId} in property ${propertyId}`);
        return {
            success: true,
            message: 'Meter photo recorded successfully',
            meterPhotoUrl,
        };
    }
    catch (error) {
        if (error instanceof functions.https.HttpsError) {
            throw error;
        }
        console.error('[ExitMeterPhoto] Failed to record meter photo:', error);
        throw new functions.https.HttpsError('internal', `Failed to record meter photo: ${error}`);
    }
});
//# sourceMappingURL=record_exit_meter_photo.js.map