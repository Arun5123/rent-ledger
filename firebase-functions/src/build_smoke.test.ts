import fs from 'node:fs';
import path from 'node:path';

describe('Functions build configuration', () => {
  it('uses the compiled entrypoint expected by Firebase', () => {
    const packagePath = path.resolve(__dirname, '..', 'package.json');
    const packageJson = JSON.parse(fs.readFileSync(packagePath, 'utf8')) as {
      main: string;
    };

    expect(packageJson.main).toBe('lib/index.js');
  });
});
