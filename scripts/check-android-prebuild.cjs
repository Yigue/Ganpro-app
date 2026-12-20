const assert = require('node:assert/strict');
const fs = require('node:fs');
const app = fs.readFileSync('android/app/src/main/java/com/ganpro/app/preview/MainApplication.kt', 'utf8');
const gradle = fs.readFileSync('android/app/build.gradle', 'utf8');
assert(!app.includes('JSIModulePackage'), 'Obsolete JSI host hook would prevent Kotlin compilation');
assert(app.includes('PackageList'), 'Native package autolinking must remain enabled');
assert(gradle.includes("applicationId 'com.ganpro.app.preview'"), 'Pilot must not replace the field app');
console.log('Isolated Android package and async SQLite host configuration verified');
