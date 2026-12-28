import {readFileSync, rmSync} from 'node:fs';

// Use the runner's cache scope, including the base branch of a pull request.
const jobs = Object.keys(JSON.parse(readFileSync('data/plan.json')).jobs);
const cache = await import('@actions/cache').catch(error => console.warn(error.message));
async function restore(key) {
  const path = `data/${key}`;
  const hit = await cache.restoreCache([path], key).catch(error => console.warn(error.message));
  if (hit !== key) rmSync(path, {recursive: true, force: true});
}
if (cache) {
  for (let i = 0; i < jobs.length; i += 8) await Promise.all(jobs.slice(i, i + 8).map(restore));
}
