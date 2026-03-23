export interface IssuePayload {
  title: string;
  body: string;
  labels?: string[];
}

export interface IssueResult {
  number: number;
  url: string;
}

/**
 * Create a GitHub Issue using native fetch.
 * Zero dependencies -- uses the GitHub REST API directly.
 *
 * @param repo - Repository in "owner/repo" format
 * @param token - GitHub personal access token
 * @param payload - Issue title, body, and optional labels
 * @returns The created issue number and URL
 */
export async function createGitHubIssue(
  repo: string,
  token: string,
  payload: IssuePayload,
): Promise<IssueResult> {
  const response = await fetch(
    `https://api.github.com/repos/${repo}/issues`,
    {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${token}`,
        'Content-Type': 'application/json',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      },
      body: JSON.stringify({
        title: payload.title,
        body: payload.body,
        labels: payload.labels,
      }),
    },
  );

  if (!response.ok) {
    throw new Error(
      `GitHub API error: ${response.status} ${response.statusText}`,
    );
  }

  const data = await response.json();
  return {
    number: data.number,
    url: data.html_url,
  };
}
