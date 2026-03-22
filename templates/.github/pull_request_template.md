## Platform Scope

<!-- Which platform does this PR target? -->
- [ ] Windows only (`dev/windows` → `master`)
- [ ] macOS only (`dev/macos` → `master`)
- [ ] Shared/cross-platform (both platforms affected)

## What Changed

<!-- 1-3 bullet points -->

## Files Touched

### Platform-specific (safe to merge independently)
<!-- e.g., platform/windows/app_discovery.rs -->

### Shared (requires both-platform CI pass)
<!-- e.g., models.rs, commands.rs, platform/mod.rs, any frontend -->

## Testing

- [ ] Built and tested on target OS
- [ ] `cargo check` passes
- [ ] `cargo test` passes
- [ ] `pnpm build` passes (if frontend changed)
- [ ] No regressions in overlay functionality (Phase 1)

## Cross-Platform Notes

<!-- Does this change affect the shared trait, models, or IPC commands?
     If yes, the other platform branch will need to pull master after merge. -->
