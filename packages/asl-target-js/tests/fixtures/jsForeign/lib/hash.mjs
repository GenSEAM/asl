import { createHash } from 'node:crypto';

export function sha256(text) {
  return createHash('sha256').update(text, 'utf8').digest('hex');
}

export async function later(n) {
  await new Promise((resolve) => setTimeout(resolve, 5));
  return { doubled: n * 2, tag: 'later' };
}
