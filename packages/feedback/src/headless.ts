import { createGitHubIssue } from './github.js';
import type { FeedbackConfig, FeedbackData } from './types.js';

/**
 * Submit feedback without any DOM rendering.
 * Tree-shakeable separate entry point for server-side or headless usage.
 *
 * @param config - Repository and authentication configuration
 * @param data - Feedback data to submit
 * @returns The created issue number and URL
 */
export async function submitFeedback(
  config: FeedbackConfig,
  data: FeedbackData,
): Promise<{ issueNumber: number; issueUrl: string }> {
  const body = [
    `## ${data.type === 'bug' ? 'Bug Report' : data.type === 'crash' ? 'Crash Report' : 'Feedback'}`,
    '',
    data.description,
    '',
    '## Metadata',
    '',
    '| Key | Value |',
    '|-----|-------|',
    ...Object.entries(data.metadata ?? {}).map(
      ([key, value]) => `| ${key} | ${value} |`,
    ),
  ].join('\n');

  try {
    const result = await createGitHubIssue(config.repo, config.token, {
      title: data.title,
      body,
      labels: config.labels,
    });

    config.onSubmit?.(data);

    return {
      issueNumber: result.number,
      issueUrl: result.url,
    };
  } catch (err) {
    const error = err instanceof Error ? err : new Error(String(err));
    config.onError?.(error);
    throw error;
  }
}

export type { FeedbackConfig, FeedbackData } from './types.js';
