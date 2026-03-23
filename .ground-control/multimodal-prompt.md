Analyze this UI screenshot for visual quality issues.

Evaluate each criterion and respond with ONLY a JSON object:

{
  "layout": { "pass": true/false, "detail": "..." },
  "readability": { "pass": true/false, "detail": "..." },
  "overlaps": { "pass": true/false, "detail": "..." },
  "alignment": { "pass": true/false, "detail": "..." },
  "color_contrast": { "pass": true/false, "detail": "..." },
  "overall": { "pass": true/false, "summary": "..." }
}

Criteria:
- layout: Elements arranged in logical groups, no broken grid
- readability: All text readable against its background
- overlaps: No unintentional element overlap or clipping
- alignment: Consistent margins, padding, and alignment
- color_contrast: Sufficient contrast for accessibility

Be strict on overlaps and readability. Be lenient on minor alignment differences.

---

## Cross-Platform Visual Comparison

Compare these two screenshots from different platforms (Windows and macOS) for design principle cohesion.

Evaluate and respond with ONLY a JSON object:

{
  "layout_structure": { "cohesive": true/false, "detail": "..." },
  "spacing_ratios": { "cohesive": true/false, "detail": "..." },
  "color_palette": { "cohesive": true/false, "detail": "..." },
  "typography_hierarchy": { "cohesive": true/false, "detail": "..." },
  "overall": { "cohesive": true/false, "summary": "..." }
}

IMPORTANT: Allow for platform-native rendering differences:
- System chrome (title bars, window borders) -- IGNORE differences
- Font rendering (subpixel antialiasing, font weight) -- IGNORE minor differences
- Scrollbar styles -- IGNORE differences
- System fonts -- IGNORE if same family intent (both sans-serif)

Focus ONLY on whether the design INTENT is cohesive across platforms:
- Same layout structure and element hierarchy
- Proportional spacing (not pixel-identical)
- Same color palette choices
- Same typography hierarchy (heading > subheading > body)
