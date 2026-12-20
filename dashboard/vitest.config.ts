import { defineConfig } from 'vitest/config';
import path from 'path';

export default defineConfig({
  oxc:{target:'es2022'},
  resolve: { alias: { '@': path.resolve(__dirname) } },
  test: { include: ['lib/**/*.test.ts'] },
});
