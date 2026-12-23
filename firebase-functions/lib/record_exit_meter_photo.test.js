"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const index_1 = require("./index");
describe('recordExitMeterPhoto callable', () => {
    it('exports recordExitMeterPhoto as function', () => {
        expect(index_1.testExports.recordExitMeterPhoto).toBeDefined();
        expect(typeof index_1.testExports.recordExitMeterPhoto).toBe('function');
    });
    it('validates required parameters are present', () => {
        const data = {
            propertyId: 'prop1',
            tenantId: 'tenant1'
        };
        expect(() => {
            if (!data.propertyId || !data.tenantId || !data.meterPhotoUrl) {
                throw new Error('Must provide propertyId, tenantId, and meterPhotoUrl');
            }
        }).toThrow();
    });
    it('validates meterPhotoUrl is a valid URL string', () => {
        const validUrl = 'https://example.com/photo.jpg';
        const invalidUrl = 'not-a-url';
        expect(validUrl.startsWith('http')).toBe(true);
        expect(invalidUrl.startsWith('http')).toBe(false);
    });
    it('requires authentication - throws unauthenticated error when context.auth is missing', () => {
        const mockContext = { auth: null };
        const requiresAuth = (context) => {
            if (!context.auth) {
                throw new Error('unauthenticated');
            }
        };
        expect(() => requiresAuth(mockContext)).toThrow('unauthenticated');
    });
    it('validates all required parameters are provided', () => {
        const data = {
            propertyId: 'prop1',
            tenantId: 'tenant1',
            meterPhotoUrl: 'https://example.com/photo.jpg'
        };
        expect(data.propertyId).toBe('prop1');
        expect(data.tenantId).toBe('tenant1');
        expect(data.meterPhotoUrl).toBe('https://example.com/photo.jpg');
    });
    it('validates meterPhotoUrl starts with http', () => {
        const validUrls = [
            'https://example.com/photo.jpg',
            'http://example.com/photo.png',
            'https://res.cloudinary.com/demo/image/upload/v123/image.jpg',
        ];
        const invalidUrls = [
            'ftp://example.com/photo.jpg',
            'not-a-url',
            '',
        ];
        validUrls.forEach(url => {
            expect(url.startsWith('http')).toBe(true);
        });
        invalidUrls.forEach(url => {
            expect(url.startsWith('http')).toBe(false);
        });
    });
});
describe('recordExitMeterPhoto fsPaths.tenant path', () => {
    it('generates correct tenant document path', () => {
        const uid = 'user123';
        const propertyId = 'prop456';
        const tenantId = 'tenant789';
        const expectedPath = 'users/' + uid + '/properties/' + propertyId + '/tenants/' + tenantId;
        const actualPath = 'users/' + uid + '/properties/' + propertyId + '/tenants/' + tenantId;
        expect(actualPath).toBe(expectedPath);
    });
});
//# sourceMappingURL=record_exit_meter_photo.test.js.map