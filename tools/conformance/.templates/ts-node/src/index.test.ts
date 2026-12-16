import { describe, expect, it } from 'vitest';
import { greet } from './index.js';

describe('greet', () => {
  it('salue', () => expect(greet('Ada')).toBe('Bonjour, Ada !'));
});
