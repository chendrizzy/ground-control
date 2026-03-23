export interface FeedbackConfig {
  repo: string;
  token: string;
  labels?: string[];
  onSubmit?: (data: FeedbackData) => void;
  onError?: (error: Error) => void;
}

export interface FeedbackData {
  type: 'bug' | 'feedback' | 'crash';
  title: string;
  description: string;
  metadata?: Record<string, string>;
}

export interface FeedbackTheme {
  primaryColor: string;
  fontFamily: string;
  borderRadius: string;
  backgroundColor: string;
  textColor: string;
  colorScheme: 'light' | 'dark';
}

export interface CrashReport {
  message: string;
  stack: string;
  url: string;
  userAgent: string;
  timestamp: string;
  context?: Record<string, string>;
}

export interface WidgetOptions extends FeedbackConfig {
  position?: 'bottom-right' | 'bottom-left' | 'top-right' | 'top-left';
  triggerText?: string;
  theme?: Partial<FeedbackTheme>;
}
