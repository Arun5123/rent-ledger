"use strict";
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
Object.defineProperty(exports, "__esModule", { value: true });
const node_fs_1 = __importDefault(require("node:fs"));
const node_path_1 = __importDefault(require("node:path"));
describe('Functions build configuration', () => {
    it('uses the compiled entrypoint expected by Firebase', () => {
        const packagePath = node_path_1.default.resolve(__dirname, '..', 'package.json');
        const packageJson = JSON.parse(node_fs_1.default.readFileSync(packagePath, 'utf8'));
        expect(packageJson.main).toBe('lib/index.js');
    });
});
//# sourceMappingURL=build_smoke.test.js.map