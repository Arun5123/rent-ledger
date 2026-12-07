const {execFileSync} = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');

const expectedFunctions = [
  'monthlyLedgerRollup',
  'onTransactionChange',
  'onTenantChange',
  'rebuildLedgerForPeriod',
  'rebuildLedgersBatch',
  'fcmRentReminders',
  'fcmCleanupTokens',
  'sendFcmRentReminder',
];

function collectNames(value, names = []) {
  if (!value || typeof value !== 'object') return names;
  if (typeof value.name === 'string') names.push(value.name);
  for (const child of Object.values(value)) collectNames(child, names);
  return names;
}

function parseArguments(argv) {
  const options = {};
  for (let index = 0; index < argv.length; index += 1) {
    const argument = argv[index];
    if (argument === '--local') options.local = true;
    if (argument === '--project') options.project = argv[++index];
    if (argument === '--token') options.token = argv[++index];
  }
  return options;
}

function checkLocalBuild() {
  const packagePath = path.resolve(__dirname, '..', 'package.json');
  const packageJson = JSON.parse(fs.readFileSync(packagePath, 'utf8'));
  const entrypoint = path.resolve(path.dirname(packagePath), packageJson.main);

  if (!fs.existsSync(entrypoint)) {
    throw new Error(`Missing compiled Functions entrypoint: ${entrypoint}`);
  }
  const exports = require(entrypoint);
  const missing = expectedFunctions.filter((name) => !exports[name]);
  if (missing.length > 0) {
    throw new Error(`Compiled entrypoint is missing exports: ${missing.join(', ')}`);
  }
  console.log(`Local Functions build is healthy: ${entrypoint}`);
}

function checkDeployment(options) {
  if (!options.project) throw new Error('--project is required for a deployment check');
  const args = ['functions:list', '--json', '--project', options.project];
  if (options.token) args.push('--token', options.token);
  const output = execFileSync('firebase', args, {encoding: 'utf8'});
  const payload = JSON.parse(output);
  const deployed = new Set(collectNames(payload));
  const missing = expectedFunctions.filter((name) => !deployed.has(name));
  if (missing.length > 0) {
    throw new Error(`Deployment is missing Functions: ${missing.join(', ')}`);
  }
  console.log(`Deployment smoke check passed for project ${options.project}`);
}

const options = parseArguments(process.argv.slice(2));
if (options.local) checkLocalBuild();
else checkDeployment(options);
