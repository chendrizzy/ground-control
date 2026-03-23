import { detectThemeDeferred } from './styles.js';
import { createGitHubIssue } from './github.js';
import type { WidgetOptions, FeedbackData, FeedbackTheme } from './types.js';

export interface FeedbackWidget {
  show(): void;
  hide(): void;
  destroy(): void;
}

const POSITION_STYLES: Record<string, { bottom?: string; top?: string; left?: string; right?: string }> = {
  'bottom-right': { bottom: '20px', right: '20px' },
  'bottom-left': { bottom: '20px', left: '20px' },
  'top-right': { top: '20px', right: '20px' },
  'top-left': { top: '20px', left: '20px' },
};

function buildStyles(theme: FeedbackTheme): string {
  return `
    .gc-feedback-trigger {
      position: fixed;
      z-index: 99999;
      padding: 12px 20px;
      border: none;
      border-radius: ${theme.borderRadius};
      background-color: ${theme.primaryColor};
      color: #ffffff;
      font-family: ${theme.fontFamily};
      font-size: 14px;
      font-weight: 600;
      cursor: pointer;
      box-shadow: 0 4px 12px rgba(0, 0, 0, 0.15);
      transition: opacity 0.2s, transform 0.2s;
    }
    .gc-feedback-trigger:hover {
      opacity: 0.9;
      transform: translateY(-1px);
    }
    .gc-feedback-overlay {
      position: fixed;
      inset: 0;
      z-index: 100000;
      display: flex;
      align-items: center;
      justify-content: center;
      background-color: rgba(0, 0, 0, 0.5);
      opacity: 0;
      transition: opacity 0.2s;
    }
    .gc-feedback-overlay.gc-feedback-visible {
      opacity: 1;
    }
    .gc-feedback-modal {
      width: 90%;
      max-width: 480px;
      padding: 24px;
      border-radius: ${theme.borderRadius};
      background-color: ${theme.backgroundColor};
      color: ${theme.textColor};
      font-family: ${theme.fontFamily};
      box-shadow: 0 8px 32px rgba(0, 0, 0, 0.2);
    }
    .gc-feedback-modal h2 {
      margin: 0 0 16px;
      font-size: 18px;
      font-weight: 600;
    }
    .gc-feedback-field {
      display: flex;
      flex-direction: column;
      margin-bottom: 12px;
    }
    .gc-feedback-field label {
      margin-bottom: 4px;
      font-size: 13px;
      font-weight: 500;
      opacity: 0.8;
    }
    .gc-feedback-field input,
    .gc-feedback-field textarea,
    .gc-feedback-field select {
      padding: 8px 12px;
      border: 1px solid ${theme.colorScheme === 'dark' ? '#444' : '#ccc'};
      border-radius: 4px;
      background-color: ${theme.colorScheme === 'dark' ? '#2a2a3e' : '#f8f8f8'};
      color: ${theme.textColor};
      font-family: ${theme.fontFamily};
      font-size: 14px;
    }
    .gc-feedback-field textarea {
      min-height: 100px;
      resize: vertical;
    }
    .gc-feedback-actions {
      display: flex;
      justify-content: flex-end;
      gap: 8px;
      margin-top: 16px;
    }
    .gc-feedback-btn {
      padding: 8px 16px;
      border: none;
      border-radius: 4px;
      font-family: ${theme.fontFamily};
      font-size: 14px;
      font-weight: 500;
      cursor: pointer;
      transition: opacity 0.15s;
    }
    .gc-feedback-btn:hover {
      opacity: 0.85;
    }
    .gc-feedback-btn-primary {
      background-color: ${theme.primaryColor};
      color: #ffffff;
    }
    .gc-feedback-btn-secondary {
      background-color: transparent;
      color: ${theme.textColor};
      border: 1px solid ${theme.colorScheme === 'dark' ? '#444' : '#ccc'};
    }
    .gc-feedback-status {
      margin-top: 12px;
      padding: 8px 12px;
      border-radius: 4px;
      font-size: 13px;
      text-align: center;
    }
    .gc-feedback-status-success {
      background-color: ${theme.colorScheme === 'dark' ? '#1a3a2a' : '#e6f9e6'};
      color: ${theme.colorScheme === 'dark' ? '#6fdc8c' : '#1a7a1a'};
    }
    .gc-feedback-status-error {
      background-color: ${theme.colorScheme === 'dark' ? '#3a1a1a' : '#f9e6e6'};
      color: ${theme.colorScheme === 'dark' ? '#dc6f6f' : '#7a1a1a'};
    }
    .gc-feedback-hidden {
      display: none !important;
    }
  `;
}

/** Create a DOM element helper */
function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  attrs?: Record<string, string>,
  textContent?: string,
): HTMLElementTagNameMap[K] {
  const element = document.createElement(tag);
  if (attrs) {
    for (const [key, value] of Object.entries(attrs)) {
      element.setAttribute(key, value);
    }
  }
  if (textContent !== undefined) {
    element.textContent = textContent;
  }
  return element;
}

/** Build the modal form using safe DOM methods (no innerHTML) */
function buildModalContent(): HTMLElement {
  const modal = el('div', { class: 'gc-feedback-modal' });

  // Title
  const heading = el('h2', undefined, 'Submit Feedback');
  modal.appendChild(heading);

  // Title field
  const titleField = el('div', { class: 'gc-feedback-field' });
  titleField.appendChild(el('label', { for: 'gc-feedback-title' }, 'Title *'));
  titleField.appendChild(
    el('input', {
      type: 'text',
      id: 'gc-feedback-title',
      required: 'true',
      placeholder: 'Brief summary of the issue',
    }),
  );
  modal.appendChild(titleField);

  // Type field
  const typeField = el('div', { class: 'gc-feedback-field' });
  typeField.appendChild(el('label', { for: 'gc-feedback-type' }, 'Type'));
  const select = el('select', { id: 'gc-feedback-type' });
  const optBug = el('option', { value: 'bug' }, 'Bug Report');
  const optFeedback = el('option', { value: 'feedback' }, 'Feedback');
  select.appendChild(optBug);
  select.appendChild(optFeedback);
  typeField.appendChild(select);
  modal.appendChild(typeField);

  // Description field
  const descField = el('div', { class: 'gc-feedback-field' });
  descField.appendChild(el('label', { for: 'gc-feedback-desc' }, 'Description *'));
  descField.appendChild(
    el('textarea', {
      id: 'gc-feedback-desc',
      required: 'true',
      placeholder: 'What happened? What did you expect?',
    }),
  );
  modal.appendChild(descField);

  // Actions
  const actions = el('div', { class: 'gc-feedback-actions' });
  const cancelBtn = el(
    'button',
    { type: 'button', class: 'gc-feedback-btn gc-feedback-btn-secondary gc-feedback-cancel' },
    'Cancel',
  );
  const submitBtn = el(
    'button',
    { type: 'button', class: 'gc-feedback-btn gc-feedback-btn-primary gc-feedback-submit' },
    'Submit',
  );
  actions.appendChild(cancelBtn);
  actions.appendChild(submitBtn);
  modal.appendChild(actions);

  // Status div (hidden by default)
  const statusDiv = el('div', { class: 'gc-feedback-status gc-feedback-hidden' });
  modal.appendChild(statusDiv);

  return modal;
}

/**
 * Create a feedback widget that renders in the DOM.
 * Uses vanilla DOM manipulation -- no framework dependencies.
 * CSS class prefix gc-feedback-* for scoping.
 */
export function createFeedbackWidget(options: WidgetOptions): FeedbackWidget {
  const position = options.position ?? 'bottom-right';
  const triggerText = options.triggerText ?? 'Report Issue';

  // Container for all widget elements
  const container = el('div', { class: 'gc-feedback-container' });

  // Style element
  const styleEl = document.createElement('style');
  styleEl.setAttribute('data-gc-feedback', 'true');

  // Trigger button
  const trigger = el('button', { class: 'gc-feedback-trigger' }, triggerText);
  const posStyles = POSITION_STYLES[position];
  if (posStyles) {
    Object.assign(trigger.style, posStyles);
  }

  // Overlay
  const overlay = el('div', { class: 'gc-feedback-overlay gc-feedback-hidden' });

  // Modal (built with safe DOM methods)
  const modal = buildModalContent();
  overlay.appendChild(modal);

  container.appendChild(styleEl);
  container.appendChild(trigger);
  container.appendChild(overlay);

  // Apply theme (deferred to ensure styles are computed)
  detectThemeDeferred((detectedTheme: FeedbackTheme) => {
    const theme: FeedbackTheme = {
      ...detectedTheme,
      ...options.theme,
    };
    styleEl.textContent = buildStyles(theme);
  });

  // Mount to DOM
  document.body.appendChild(container);

  // Event handlers
  const showModal = () => {
    overlay.classList.remove('gc-feedback-hidden');
    requestAnimationFrame(() => {
      overlay.classList.add('gc-feedback-visible');
    });
  };

  const hideModal = () => {
    overlay.classList.remove('gc-feedback-visible');
    overlay.classList.add('gc-feedback-hidden');
    // Reset form
    const titleInput = modal.querySelector('#gc-feedback-title') as HTMLInputElement;
    const descInput = modal.querySelector('#gc-feedback-desc') as HTMLTextAreaElement;
    const typeSelect = modal.querySelector('#gc-feedback-type') as HTMLSelectElement;
    const statusDiv = modal.querySelector('.gc-feedback-status') as HTMLElement;
    if (titleInput) titleInput.value = '';
    if (descInput) descInput.value = '';
    if (typeSelect) typeSelect.selectedIndex = 0;
    if (statusDiv) {
      statusDiv.classList.add('gc-feedback-hidden');
      statusDiv.className = 'gc-feedback-status gc-feedback-hidden';
      statusDiv.textContent = '';
    }
  };

  const handleSubmit = async () => {
    const titleInput = modal.querySelector('#gc-feedback-title') as HTMLInputElement;
    const descInput = modal.querySelector('#gc-feedback-desc') as HTMLTextAreaElement;
    const typeSelect = modal.querySelector('#gc-feedback-type') as HTMLSelectElement;
    const statusDiv = modal.querySelector('.gc-feedback-status') as HTMLElement;
    const submitBtn = modal.querySelector('.gc-feedback-submit') as HTMLButtonElement;

    const title = titleInput?.value?.trim();
    const description = descInput?.value?.trim();

    if (!title || !description) {
      statusDiv.textContent = 'Please fill in both title and description.';
      statusDiv.className = 'gc-feedback-status gc-feedback-status-error';
      statusDiv.classList.remove('gc-feedback-hidden');
      return;
    }

    const feedbackType = (typeSelect?.value ?? 'bug') as 'bug' | 'feedback';

    const data: FeedbackData = {
      type: feedbackType,
      title,
      description,
      metadata: {
        url: window.location.href,
        userAgent: navigator.userAgent,
        timestamp: new Date().toISOString(),
      },
    };

    if (submitBtn) submitBtn.disabled = true;

    try {
      const body = [
        `## ${data.type === 'bug' ? 'Bug Report' : 'Feedback'}`,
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

      const result = await createGitHubIssue(options.repo, options.token, {
        title: data.title,
        body,
        labels: options.labels,
      });

      options.onSubmit?.(data);

      statusDiv.textContent = `Issue #${result.number} created successfully!`;
      statusDiv.className = 'gc-feedback-status gc-feedback-status-success';
      statusDiv.classList.remove('gc-feedback-hidden');

      setTimeout(hideModal, 2000);
    } catch (err) {
      const error = err instanceof Error ? err : new Error(String(err));
      if (options.onError) {
        options.onError(error);
      }
      statusDiv.textContent = `Error: ${error.message}`;
      statusDiv.className = 'gc-feedback-status gc-feedback-status-error';
      statusDiv.classList.remove('gc-feedback-hidden');
    } finally {
      if (submitBtn) submitBtn.disabled = false;
    }
  };

  trigger.addEventListener('click', showModal);
  overlay.addEventListener('click', (e) => {
    if (e.target === overlay) hideModal();
  });
  modal.querySelector('.gc-feedback-cancel')?.addEventListener('click', hideModal);
  modal.querySelector('.gc-feedback-submit')?.addEventListener('click', handleSubmit);

  return {
    show() {
      trigger.classList.remove('gc-feedback-hidden');
    },
    hide() {
      trigger.classList.add('gc-feedback-hidden');
      hideModal();
    },
    destroy() {
      trigger.removeEventListener('click', showModal);
      container.remove();
    },
  };
}
