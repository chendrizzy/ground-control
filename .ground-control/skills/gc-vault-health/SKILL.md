---
name: gc-vault-health
description: Run vault health check -- counts stale entries, checks reference counts, reports metrics
user-invocable: true
disable-model-invocation: true
---

# /gc:vault-health

Run a health check on the `.knowledge` vault. Performs a full maintenance cycle (flag stale, archive, update references, promote validated) and reports entry counts, status breakdown, staleness, and any warnings.

## Steps

1. **Check if vault exists:**
   ```bash
   test -d .knowledge
   ```

2. **If vault does NOT exist:**
   Report:
   > Knowledge vault not initialized. You can initialize it with:
   > ```bash
   > source .ground-control/scripts/vault.sh && vault_init
   > ```

   And stop.

3. **If vault exists, run full vault maintenance cycle:**

   ```bash
   # Source vault module
   source .ground-control/scripts/vault.sh

   # Run full vault maintenance cycle
   vault_flag_stale
   vault_archive_flagged
   vault_update_references
   vault_promote_validated
   vault_health_check
   vault_generate_index
   vault_check_evolution
   ```

4. **Display the health report:**

   Read and display the generated health report:
   ```bash
   cat .knowledge/_meta/health.md
   ```

   Format the output as:
   ```
   ============================================
    Knowledge Vault Health
   ============================================
    Total Entries:    {from health.md}
    Active:           {from health.md}
    Validated:        {from health.md}
    Flagged:          {from health.md}
    Archived:         {from health.md}
    Stalest Entry:    {date} ({entry name})
    Warnings:         {any issues or "None"}
   ============================================
   ```

## Quick Reference

The vault.sh module handles all operations. Key functions:
- `vault_health_check` -- Writes metrics to `_meta/health.md`
- `vault_flag_stale` -- Flags entries older than configured `stale_days`
- `vault_archive_flagged` -- Archives entries flagged for configured `archive_days`
- `vault_update_references` -- Recounts `[[wikilink]]` references for all entries
- `vault_promote_validated` -- Promotes entries with 3+ references to validated
- `vault_generate_index` -- Rebuilds `_meta/index.md`
- `vault_check_evolution` -- Creates Issues when tags exceed threshold (5+ entries)
