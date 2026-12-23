import * as functions from 'firebase-functions';
/**
 * Callable function to record a meter photo for tenant exit settlement.
 * This updates the tenant's exitDetails with the meterPhotoUrl.
 */
export declare const recordExitMeterPhoto: functions.HttpsFunction & functions.Runnable<any>;
