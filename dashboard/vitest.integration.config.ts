import {defineConfig} from 'vitest/config';
import path from 'node:path';
export default defineConfig({
  oxc:{target:'es2022'},resolve:{alias:{'@':path.resolve(__dirname)}},test:{include:['tests/db/**/*.test.ts'],fileParallelism:false,maxWorkers:1,testTimeout:20000,hookTimeout:20000}});
