#!/usr/bin/env node
import { readChangelog, versionFiles } from './version.mjs';

try {
  const root = process.cwd();
  const { version } = versionFiles(root);
  readChangelog(root, version);
  if (process.env.TAG !== undefined && process.env.TAG !== `v${version}`) {
    throw new Error(`Tag ${process.env.TAG} does not match VERSION (${version})`);
  }
  console.log(`Version metadata and changelog match ${version}`);
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
