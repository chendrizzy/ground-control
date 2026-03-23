---
name: gc-vault-health
description: Run vault health check -- counts stale entries, checks reference counts, reports metrics
user-invocable: true
disable-model-invocation: true
---

# /gc:vault-health

Run a health check on the `.knowledge` vault. Reports entry counts, status breakdown, staleness, and any warnings.

## Steps

1. **Check if vault exists:**
   ```bash
   test -d .knowledge
   ```

2. **If vault does NOT exist:**
   Report:
   > Knowledge vault not initialized. Vault will be created in Phase 4.
   > Run `gc init` after Phase 4 to set up the vault.

   And stop.

3. **If vault exists:**

   a. **Count total entries:**
      ```bash
      find .knowledge -name "*.md" -not -path ".knowledge/_meta/*" | wc -l
      ```

   b. **Count entries by status** (grep YAML frontmatter `status:` field):
      - `active` entries
      - `flagged` entries
      - `archived` entries

   c. **Find stalest entry:**
      Check the `updated` field in each entry's YAML frontmatter and report the oldest date.

   d. **Read health metadata:**
      Read `.knowledge/_meta/health.md` if it exists.

   e. **Display health report:**
      ```
      ============================================
       Knowledge Vault Health
      ============================================
       Total Entries:    {N}
       Active:           {N}
       Flagged:          {N}
       Archived:         {N}
       Stalest Entry:    {date} ({entry name})
       Warnings:         {any issues or "None"}
      ============================================
      ```
