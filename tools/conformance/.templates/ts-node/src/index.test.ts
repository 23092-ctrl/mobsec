import { describe, expect, it } from 'vitest';
import { greet } from './index.js';

describe('greet', () => {
  it('greets', () => expect(greet('Ada')).toBe('Hello, Ada!'));
});
