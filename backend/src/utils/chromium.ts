import fs from 'fs';
import { config } from '../config/env';

const CANDIDATE_PATHS = [
  '/usr/bin/chromium-browser',
  '/usr/bin/chromium',
  '/usr/bin/google-chrome',
  'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
  'C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe',
  'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
  'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
];

export function resolveChromiumPath(): string {
  if (config.chromiumPath && fs.existsSync(config.chromiumPath)) {
    return config.chromiumPath;
  }
  for (const candidate of CANDIDATE_PATHS) {
    if (fs.existsSync(candidate)) {
      return candidate;
    }
  }
  throw new Error(
    'تعذر العثور على متصفح Chromium أو Chrome لتوليد ملف PDF. يرجى ضبط CHROMIUM_PATH',
  );
}
