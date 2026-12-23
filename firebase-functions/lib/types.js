"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.fsPaths = exports.PropertyStatus = exports.TenantStatus = exports.TransactionCategory = exports.TransactionType = void 0;
exports.isWaiver = isWaiver;
/** Transaction type enum - must match Dart enums.dart */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
var TransactionType;
(function (TransactionType) {
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TransactionType["RENT_PAYMENT"] = "RENT_PAYMENT";
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TransactionType["MAINTENANCE_FEE"] = "MAINTENANCE_FEE";
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TransactionType["EB_BILL"] = "EB_BILL";
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TransactionType["WATER_BILL"] = "WATER_BILL";
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TransactionType["ADVANCE_RECEIVED"] = "ADVANCE_RECEIVED";
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TransactionType["ADVANCE_REFUND"] = "ADVANCE_REFUND";
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TransactionType["PROPERTY_EXPENSE"] = "PROPERTY_EXPENSE";
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TransactionType["OTHER"] = "OTHER";
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TransactionType["WAIVER"] = "WAIVER";
})(TransactionType || (exports.TransactionType = TransactionType = {}));
/** Category for transactions */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
var TransactionCategory;
(function (TransactionCategory) {
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TransactionCategory["INCOME"] = "INCOME";
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TransactionCategory["EXPENSE"] = "EXPENSE";
})(TransactionCategory || (exports.TransactionCategory = TransactionCategory = {}));
/** Tenant status enum */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
var TenantStatus;
(function (TenantStatus) {
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TenantStatus["ACTIVE"] = "ACTIVE";
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    TenantStatus["EXITED"] = "EXITED";
})(TenantStatus || (exports.TenantStatus = TenantStatus = {}));
/** Property status enum */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
var PropertyStatus;
(function (PropertyStatus) {
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    PropertyStatus["VACANT"] = "VACANT";
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    PropertyStatus["OCCUPIED"] = "OCCUPIED";
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    PropertyStatus["UNDER_MAINTENANCE"] = "UNDER_MAINTENANCE";
})(PropertyStatus || (exports.PropertyStatus = PropertyStatus = {}));
/** Helper function to check if a transaction type is a waiver */
function isWaiver(type) {
    return type === TransactionType.WAIVER;
}
/** Firestore collection paths */
exports.fsPaths = {
    user: (uid) => `users/${uid}`,
    properties: (uid) => `users/${uid}/properties`,
    property: (uid, propertyId) => `users/${uid}/properties/${propertyId}`,
    transactions: (uid, propertyId) => `users/${uid}/properties/${propertyId}/transactions`,
    monthlyLedgers: (uid) => `users/${uid}/monthly_ledgers`,
    tenant: (uid, propertyId, tenantId) => `users/${uid}/properties/${propertyId}/tenants/${tenantId}`,
};
//# sourceMappingURL=types.js.map