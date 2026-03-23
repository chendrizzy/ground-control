# Deferred Items - Phase 07 Build Validation

## Pre-existing Test Failures

### cli-scaffold.test.ts - SCAFFOLD_MANIFEST.dirs undefined
- **File:** tests/unit/cli-scaffold.test.ts:211
- **Error:** `TypeError: Cannot read properties of undefined (reading 'dirs')`
- **Scope:** 4 tests in "scaffold manifest validation" suite
- **Note:** Pre-existing failure confirmed by running tests on clean master (before 07-02 changes). Not caused by dependency changes.
- **Likely cause:** SCAFFOLD_MANIFEST export missing or restructured in scaffold module
