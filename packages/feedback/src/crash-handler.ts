import { createGitHubIssue } from './github.js';
import type { FeedbackConfig, CrashReport } from './types.js';

/** Minimum interval between crash reports (ms) to prevent flood */
const DEBOUNCE_MS = 5000;

/**
 * Install a global crash handler that auto-creates GitHub Issues
 * from uncaught errors and unhandled promise rejections.
 *
 * Returns a cleanup function that removes the event handlers.
 *
 * @param config - Repository and authentication configuration
 * @returns Cleanup function to uninstall the crash handler
 */
export function installCrashHandler(config: FeedbackConfig): () => void {
  let lastCrashTime = 0;

  function buildCrashReport(
    message: string,
    stack: string,
  ): CrashReport {
    return {
      message,
      stack,
      url: typeof window !== 'undefined' ? window.location.href : 'unknown',
      userAgent: typeof navigator !== 'undefined' ? navigator.userAgent : 'unknown',
      timestamp: new Date().toISOString(),
      context: undefined,
    };
  }

  function formatIssueBody(report: CrashReport): string {
    return [
      '## Crash Report',
      '',
      '```',
      report.stack || report.message,
      '```',
      '',
      '## Environment',
      '',
      '| Key | Value |',
      '|-----|-------|',
      `| URL | ${report.url} |`,
      `| User Agent | ${report.userAgent} |`,
      `| Timestamp | ${report.timestamp} |`,
      ...(report.context
        ? Object.entries(report.context).map(
            ([key, value]) => `| ${key} | ${value} |`,
          )
        : []),
    ].join('\n');
  }

  async function reportCrash(message: string, stack: string): Promise<void> {
    const now = Date.now();
    if (now - lastCrashTime < DEBOUNCE_MS) {
      return; // Debounce: skip if another crash reported within 5 seconds
    }
    lastCrashTime = now;

    const report = buildCrashReport(message, stack);
    const truncatedMessage = message.length > 80
      ? message.substring(0, 80) + '...'
      : message;

    try {
      await createGitHubIssue(config.repo, config.token, {
        title: `[Crash]: ${truncatedMessage}`,
        body: formatIssueBody(report),
        labels: ['bug', 'crash', ...(config.labels ?? [])],
      });
    } catch {
      // Silently fail -- crash reporting should not itself crash the app
    }
  }

  // window.onerror handler
  const onError = (
    event: Event | string,
    source?: string,
    lineno?: number,
    colno?: number,
    error?: Error,
  ): void => {
    const message = error?.message ?? String(event);
    const stack = error?.stack ?? `at ${source ?? 'unknown'}:${lineno ?? 0}:${colno ?? 0}`;
    reportCrash(message, stack);
  };

  // window.onunhandledrejection handler
  const onUnhandledRejection = (event: PromiseRejectionEvent): void => {
    const reason = event.reason;
    const message = reason instanceof Error
      ? reason.message
      : String(reason);
    const stack = reason instanceof Error
      ? (reason.stack ?? message)
      : message;
    reportCrash(message, stack);
  };

  // Install handlers
  window.onerror = onError;
  window.addEventListener('unhandledrejection', onUnhandledRejection);

  // Return cleanup function
  return () => {
    window.onerror = null;
    window.removeEventListener('unhandledrejection', onUnhandledRejection);
  };
}
