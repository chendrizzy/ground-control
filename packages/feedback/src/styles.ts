import type { FeedbackTheme } from './types.js';

const LIGHT_DEFAULTS: FeedbackTheme = {
  primaryColor: '#0066cc',
  backgroundColor: '#ffffff',
  textColor: '#1a1a1a',
  fontFamily: 'system-ui, -apple-system, sans-serif',
  borderRadius: '8px',
  colorScheme: 'light',
};

const DARK_DEFAULTS: FeedbackTheme = {
  primaryColor: '#6b9fff',
  backgroundColor: '#1e1e2e',
  textColor: '#e0e0e0',
  fontFamily: 'system-ui, -apple-system, sans-serif',
  borderRadius: '8px',
  colorScheme: 'dark',
};

/**
 * Parse an rgb/rgba color string and determine if it is dark.
 * Computes relative luminance as (0.299*r + 0.587*g + 0.114*b) / 255.
 * Returns true if luminance < 0.5 (dark).
 */
export function isColorDark(color: string): boolean {
  const match = color.match(
    /rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)/,
  );
  if (!match) {
    return false;
  }
  const r = parseInt(match[1], 10);
  const g = parseInt(match[2], 10);
  const b = parseInt(match[3], 10);
  const luminance = (0.299 * r + 0.587 * g + 0.114 * b) / 255;
  return luminance < 0.5;
}

/**
 * Read a CSS custom property from the document root.
 * Returns the trimmed value or null if not set.
 */
function getCSSProperty(name: string): string | null {
  if (typeof document === 'undefined') {
    return null;
  }
  const value = getComputedStyle(document.documentElement)
    .getPropertyValue(name)
    .trim();
  return value || null;
}

/**
 * Layer 1: Read CSS custom properties from the host application.
 * Checks both generic (--primary-color) and prefixed (--gc-primary-color) variants.
 */
function readCSSCustomProperties(): Partial<FeedbackTheme> {
  const theme: Partial<FeedbackTheme> = {};

  const primaryColor =
    getCSSProperty('--gc-primary-color') ??
    getCSSProperty('--primary-color');
  if (primaryColor) theme.primaryColor = primaryColor;

  const fontFamily =
    getCSSProperty('--gc-font-family') ??
    getCSSProperty('--font-family');
  if (fontFamily) theme.fontFamily = fontFamily;

  const borderRadius =
    getCSSProperty('--gc-border-radius') ??
    getCSSProperty('--border-radius');
  if (borderRadius) theme.borderRadius = borderRadius;

  const bgColor =
    getCSSProperty('--gc-background-color') ??
    getCSSProperty('--background-color');
  if (bgColor) theme.backgroundColor = bgColor;

  const textColor =
    getCSSProperty('--gc-text-color') ??
    getCSSProperty('--text-color');
  if (textColor) theme.textColor = textColor;

  return theme;
}

/**
 * Layer 2: Detect color scheme from media query and computed background luminance.
 */
function detectColorScheme(): 'light' | 'dark' {
  if (typeof window === 'undefined') {
    return 'light';
  }

  // Check media query first
  if (window.matchMedia('(prefers-color-scheme: dark)').matches) {
    return 'dark';
  }

  // Fall back to background-color luminance detection
  if (typeof document !== 'undefined') {
    const bgColor = getComputedStyle(document.documentElement).backgroundColor;
    if (bgColor && isColorDark(bgColor)) {
      return 'dark';
    }
  }

  return 'light';
}

/**
 * Detect the current theme using a 3-layer fallback chain:
 *   1. CSS custom properties from the host application
 *   2. Computed style / media query dark/light detection
 *   3. OS-native defaults
 *
 * Wraps detection in requestAnimationFrame to defer until styles are applied.
 * When called in a non-browser environment, returns defaults synchronously.
 */
export function detectTheme(): FeedbackTheme {
  // Non-browser environment: return light defaults
  if (typeof window === 'undefined' || typeof document === 'undefined') {
    return { ...LIGHT_DEFAULTS };
  }

  // Layer 2: detect color scheme
  const colorScheme = detectColorScheme();

  // Layer 3: start with OS-native defaults based on color scheme
  const defaults = colorScheme === 'dark' ? DARK_DEFAULTS : LIGHT_DEFAULTS;
  const theme: FeedbackTheme = { ...defaults };

  // Layer 1: override with CSS custom properties (highest priority)
  const cssOverrides = readCSSCustomProperties();
  if (cssOverrides.primaryColor) theme.primaryColor = cssOverrides.primaryColor;
  if (cssOverrides.fontFamily) theme.fontFamily = cssOverrides.fontFamily;
  if (cssOverrides.borderRadius) theme.borderRadius = cssOverrides.borderRadius;
  if (cssOverrides.backgroundColor) theme.backgroundColor = cssOverrides.backgroundColor;
  if (cssOverrides.textColor) theme.textColor = cssOverrides.textColor;

  return theme;
}

/**
 * Schedule theme detection after styles are applied.
 * Uses requestAnimationFrame to defer until the next paint.
 */
export function detectThemeDeferred(callback: (theme: FeedbackTheme) => void): void {
  if (typeof requestAnimationFrame === 'undefined') {
    callback(detectTheme());
    return;
  }
  requestAnimationFrame(() => {
    callback(detectTheme());
  });
}
