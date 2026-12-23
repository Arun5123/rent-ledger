import { ExitDetails } from './types';

describe('types', () => {
  describe('ExitDetails', () => {
    it('accepts meterPhotoUrl, finalMeterReading, and previousMeterReading', () => {
      const exitDetails: ExitDetails = {
        meterPhotoUrl: 'https://example.com/photo.jpg',
        finalMeterReading: 2500,
        previousMeterReading: 2000,
      };
      expect(exitDetails.meterPhotoUrl).toBe('https://example.com/photo.jpg');
      expect(exitDetails.finalMeterReading).toBe(2500);
      expect(exitDetails.previousMeterReading).toBe(2000);
    });

    it('allows meterPhotoUrl to be optional', () => {
      const exitDetails: ExitDetails = {
        meterPhotoUrl: undefined,
        finalMeterReading: 3000,
        previousMeterReading: 1500,
      };
      expect(exitDetails.meterPhotoUrl).toBeUndefined();
      expect(exitDetails.finalMeterReading).toBe(3000);
      expect(exitDetails.previousMeterReading).toBe(1500);
    });
  });
});
