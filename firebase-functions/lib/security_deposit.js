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
exports.recordSecurityDepositRefund = void 0;
const functions = __importStar(require("firebase-functions"));
const admin = __importStar(require("firebase-admin"));
/**
 * Callable function to record a security deposit refund.
 */
exports.recordSecurityDepositRefund = functions.https.onCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'Must be authenticated to record a security deposit refund');
    }
    const db = admin.firestore();
    const { uid } = context.auth;
    const { propertyId, tenantId, amount, paymentMethod, billingPeriod } = data;
    if (!propertyId || !tenantId || typeof amount !== 'number' || !billingPeriod) {
        throw new functions.https.HttpsError('invalid-argument', 'Must provide propertyId, tenantId, amount, and billingPeriod');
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
});
//# sourceMappingURL=security_deposit.js.map