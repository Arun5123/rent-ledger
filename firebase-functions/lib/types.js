"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.fsPaths = exports.PropertyStatus = exports.TenantStatus = exports.TransactionCategory = exports.TransactionType = void 0;
exports.isWaiver = isWaiver;
/** Transaction type enum - must match Dart enums.dart */
var TransactionType;
(function (TransactionType) {
    TransactionType["RENT_PAYMENT"] = "RENT_PAYMENT";
    TransactionType["MAINTENANCE_FEE"] = "MAINTENANCE_FEE";
    TransactionType["EB_BILL"] = "EB_BILL";
    TransactionType["WATER_BILL"] = "WATER_BILL";
    TransactionType["ADVANCE_RECEIVED"] = "ADVANCE_RECEIVED";
    TransactionType["ADVANCE_REFUND"] = "ADVANCE_REFUND";
    TransactionType["PROPERTY_EXPENSE"] = "PROPERTY_EXPENSE";
    TransactionType["OTHER"] = "OTHER";
    TransactionType["WAIVER"] = "WAIVER";
})(TransactionType || (exports.TransactionType = TransactionType = {}));
/** Category for transactions */
var TransactionCategory;
(function (TransactionCategory) {
    TransactionCategory["INCOME"] = "INCOME";
    TransactionCategory["EXPENSE"] = "EXPENSE";
})(TransactionCategory || (exports.TransactionCategory = TransactionCategory = {}));
/** Tenant status enum */
var TenantStatus;
(function (TenantStatus) {
    TenantStatus["ACTIVE"] = "ACTIVE";
    TenantStatus["EXITED"] = "EXITED";
})(TenantStatus || (exports.TenantStatus = TenantStatus = {}));
/** Property status enum */
var PropertyStatus;
(function (PropertyStatus) {
    PropertyStatus["VACANT"] = "VACANT";
    PropertyStatus["OCCUPIED"] = "OCCUPIED";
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
};
//# sourceMappingURL=types.js.map