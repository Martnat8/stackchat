import assert from 'node:assert/strict';
import { test } from 'node:test';
import { spawnSync } from 'node:child_process';
import { cpSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { METADATA, nextVersion, parseVersion, releaseFiles, versionFiles } from './version.mjs';

const source = fileURLToPath(new URL('../', import.meta.url));
const workflow = readFileSync(join(source, '.github/workflows/release.yml'), 'utf8');
function run(root, command, args, env = {}) {
  return spawnSync(command, args, { cwd: root, encoding: 'utf8', env: { ...process.env, ...env } });
}
function ok(result) {
  assert.equal(result.status, 0, result.error?.message || result.stderr || result.stdout);
  return result.stdout.trim();
}
function fails(result, expected) {
  assert.notEqual(result.status, 0);
  assert.match(result.stdout + result.stderr, expected);
}
function git(root, ...args) { return ok(run(root, 'git', args)); }
function contents(root, path) { return readFileSync(join(root, path), 'utf8'); }
function write(root, path, text) { writeFileSync(join(root, path), text); }
function fixture(t, version = '0.1.0b1') {
  const dir = mkdtempSync(join(tmpdir(), 'stackchat-release-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const root = join(dir, 'work');
  mkdirSync(root);
  for (const path of ['scripts', '.githooks', '.gitattributes', 'StackChat']) {
    cpSync(join(source, path), join(root, path), { recursive: true });
  }
  write(root, 'VERSION', `${version}\n`);
  write(root, 'README.md', `# StackChat\n\n**Version:** ${version}\n\nHistorical: 0.1.0b1\n`);
  const toc = 'StackChat/StackChat.toc';
  write(root, toc, contents(root, toc).replace(/^## Version: .*$/m, `## Version: ${version}`));
  write(root, 'CHANGELOG.md', `# Changelog\n\n## [Unreleased]\n\n- Improve release tooling.\n\n## [${version}]\n\n- Existing baseline.\n`);
  const remote = join(dir, 'origin.git');
  git(root, 'init', '--bare', remote);
  git(root, 'init', '-b', 'main');
  for (const [key, value] of Object.entries({
    'user.name': 'Release Test', 'user.email': 'release-test@example.invalid',
    'commit.gpgsign': 'false', 'tag.gpgsign': 'false', 'core.hooksPath': '.githooks',
  })) git(root, 'config', key, value);
  git(root, 'add', '.');
  git(root, 'commit', '-m', 'Initialize test fixture');
  git(root, 'remote', 'add', 'origin', remote);
  git(root, 'push', '-u', 'origin', 'main');
  return root;
}
function commitNotes(root) {
  const log = 'CHANGELOG.md';
  write(root, log, contents(root, log).replace('## [Unreleased]', '## [Unreleased]\n\n- Update notes.'));
  git(root, 'add', log);
  git(root, 'commit', '-m', 'Update notes');
}
function release(root, ...args) { return run(root, process.execPath, ['scripts/release.mjs', ...args]); }
function workflowStep(name) {
  const step = workflow.split(`      - name: ${name}\n`)[1];
  assert.ok(step, `Missing workflow step: ${name}`);
  const start = step.match(/^        run: (.*)$/m);
  assert.ok(start, `Missing run command: ${name}`);
  if (start[1] !== '|') return start[1];
  const lines = [];
  for (const line of step.slice(start.index + start[0].length + 1).split('\n')) {
    if (!line.startsWith('          ')) break;
    lines.push(line.slice(10));
  }
  return lines.join('\n');
}
function prCheck(root, base) {
  return run(root, 'bash', ['-c', workflowStep('Reject version changes in pull requests')], {
    BASE: base, HEAD: git(root, 'rev-parse', 'HEAD'),
  });
}
function authCheck(root, env = {}) {
  return run(root, 'bash', ['-c', workflowStep('Authorize and validate release tag')], {
    TAG: 'v0.1.0b1', ACTOR: 'owner', OWNER: 'owner', CREATED: 'true', ...env,
  });
}

test('StackChat manifest registers each shipped Lua module once', () => {
  const dir = join(source, 'StackChat');
  const toc = contents(dir, 'StackChat.toc');
  const scripts = toc.split('\n').map((line) => line.trim()).filter((line) => line.endsWith('.lua'));
  assert.ok(scripts.length > 0);
  assert.deepEqual(scripts.sort(), readdirSync(dir).filter((path) => path.endsWith('.lua')).sort());
  assert.match(toc, /^## Title: StackChat$/m);
  assert.match(toc, /^## SavedVariables: StackChatDB$/m);
});

test('production bumps reset lower components; beta progression ignores the bump', () => {
  for (const [bump, version] of [['patch', '1.2.4'], ['minor', '1.3.0'], ['major', '2.0.0']]) {
    assert.equal(nextVersion('1.2.3', 'prod', bump), version);
    assert.equal(nextVersion('1.2.3', 'dev', bump), `${version}b0`);
    assert.equal(nextVersion('0.1.0b1', 'dev', bump), '0.1.0b2');
    assert.equal(nextVersion('0.1.0b1', 'prod', bump), '0.1.0');
  }
  assert.equal(nextVersion('0.1.0', 'dev'), '0.1.1b0');
  assert.equal(nextVersion('0.1.0b9', 'dev'), '0.1.0b10');
  assert.equal(nextVersion('0.1.0b9007199254740992', 'dev'), '0.1.0b9007199254740993');
  for (const version of ['1.2.3\n', 'v1.2.3', '1.2', '01.2.3', '1.02.3', '1.2.03', '1.2.3b01', '1.2.3-beta.0', '1.2.3b-1', '1.2.3+meta']) {
    assert.throws(() => parseVersion(version), /Invalid version/);
  }
  assert.throws(() => nextVersion('0.1.0b1', 'dev', 'bad'), /Usage/);
});

test('release updates metadata, rolls notes forward and creates an annotated local tag without pushing', (t) => {
  const root = fixture(t);
  const base = git(root, 'rev-parse', 'HEAD');
  ok(release(root, 'dev', 'minor'));
  assert.equal(versionFiles(root).version, '0.1.0b2');
  assert.match(contents(root, 'README.md'), /Historical: 0\.1\.0b1/);
  assert.match(contents(root, 'CHANGELOG.md'), /## \[Unreleased\]\n\n## \[0\.1\.0b2\] - \d{4}-\d{2}-\d{2}\n\n- Improve release tooling\./);
  assert.match(contents(root, 'CHANGELOG.md'), /## \[0\.1\.0b1\]/);
  assert.equal(git(root, 'log', '-1', '--format=%s'), '[release] 0.1.0b2');
  assert.equal(git(root, 'cat-file', '-t', 'v0.1.0b2'), 'tag');
  assert.equal(git(root, 'rev-parse', 'v0.1.0b2^{}'), git(root, 'rev-parse', 'HEAD'));
  assert.equal(git(root, 'status', '--porcelain'), '');
  assert.equal(git(root, 'ls-remote', '--tags', 'origin'), '');
  assert.equal(git(root, 'ls-remote', 'origin', 'refs/heads/main').split('\t')[0], base);
  fails(release(root, 'prod'), /at least one bullet/);
  commitNotes(root);
  ok(release(root, 'prod', 'major'));
  assert.equal(versionFiles(root).version, '0.1.0');
  ok(run(root, 'bash', ['scripts/check-changelog.sh', '--range', base, 'HEAD']));
});

test('metadata inconsistencies, dirty worktrees, and release conflicts fail closed', (t) => {
  const root = fixture(t);
  const base = git(root, 'rev-parse', 'HEAD');
  for (const [path] of METADATA) {
    const saved = contents(root, path);
    write(root, path, saved.replace('0.1.0b1', '0.1.0b2'));
    assert.throws(() => releaseFiles(root, 'prod'), /must match VERSION/);
    write(root, path, saved);
  }
  fails(release(root), /Usage/);
  write(root, 'untracked', 'Unfinished');
  fails(release(root, 'dev'), /must be clean/);
  rmSync(join(root, 'untracked'));
  git(root, 'checkout', '-b', 'contribution');
  fails(release(root, 'dev'), /on main/);
  git(root, 'checkout', 'main');
  git(root, 'tag', '-a', 'v0.1.0b3', '-m', 'Published beta');
  git(root, 'push', 'origin', 'v0.1.0b3');
  git(root, 'tag', '-d', 'v0.1.0b3');
  fails(release(root, 'dev'), /decrease a pre-release/);
  git(root, 'tag', 'v0.1.0');
  fails(release(root, 'prod'), /already exists/);
  fails(release(root, 'dev'), /already a production release/);
  git(root, 'remote', 'set-url', 'origin', join(root, 'missing-remote'));
  fails(release(root, 'prod'), /Release failed/);
  assert.equal(git(root, 'rev-parse', 'HEAD'), base);
  assert.equal(git(root, 'status', '--porcelain'), '');
});

test('changelog is required in the index and in each pushed or PR commit', (t) => {
  const root = fixture(t);
  const base = git(root, 'rev-parse', 'HEAD');
  ok(run(root, 'bash', ['scripts/check-changelog.sh', '--range', '0'.repeat(40), base]));
  write(root, 'feature', 'New feature');
  git(root, 'add', 'feature');
  const notes = contents(root, 'CHANGELOG.md');
  write(root, 'CHANGELOG.md', `${notes}\n- Not staged.\n`);
  fails(run(root, 'git', ['commit', '-m', 'No staged notes']), /Every commit/);
  git(root, '-c', 'core.hooksPath=/dev/null', 'commit', '-m', 'Simulate bypass');
  commitNotes(root);
  fails(run(root, 'bash', ['scripts/check-changelog.sh', '--range', base, 'HEAD']), /each commit/);
  git(root, 'rm', 'CHANGELOG.md');
  fails(run(root, 'git', ['commit', '-m', 'Delete changelog']), /Every commit/);
});

test('PR guard rejects version changes and accepts only the approved legacy bootstrap', (t) => {
  const root = fixture(t);
  const base = git(root, 'rev-parse', 'HEAD');
  commitNotes(root);
  ok(prCheck(root, base));
  const head = git(root, 'rev-parse', 'HEAD');
  for (const path of ['VERSION', ...METADATA.map(([file]) => file)]) {
    write(root, path, contents(root, path).replace('0.1.0b1', '0.1.0b2'));
    git(root, 'add', path);
    commitNotes(root);
    fails(prCheck(root, base), /must remain at 0\.1\.0b1/);
    git(root, 'reset', '--hard', head);
  }
  git(root, 'checkout', '--orphan', 'legacy');
  git(root, 'rm', '-rf', '.');
  mkdirSync(join(root, 'BetterChat'));
  write(root, 'BetterChat/BetterChat.toc', '## Version: 0.1.0\n');
  git(root, 'add', '.');
  git(root, 'commit', '-m', 'Legacy baseline');
  const legacy = git(root, 'rev-parse', 'HEAD');
  git(root, 'rm', '-r', 'BetterChat');
  git(root, 'checkout', head, '--', '.');
  git(root, 'commit', '-m', 'Adopt StackChat 0.1.0b1');
  ok(prCheck(root, legacy));
  write(root, 'VERSION', '0.1.0b2\n');
  git(root, 'add', 'VERSION');
  commitNotes(root);
  fails(prCheck(root, legacy), /must remain at 0\.1\.0b1/);
});

test('tag validation rejects unauthorized, moved, lightweight, off-main and mismatched tags', (t) => {
  const root = fixture(t);
  git(root, 'tag', 'v0.1.0b1');
  fails(authCheck(root), /must be annotated/);
  git(root, 'tag', '-d', 'v0.1.0b1');
  commitNotes(root);
  git(root, 'tag', '-a', 'v0.1.0b1', '-m', 'Beta');
  fails(authCheck(root), /must be on main/);
  git(root, 'push', 'origin', 'main');
  ok(authCheck(root));
  git(root, 'checkout', '--detach', 'HEAD^');
  fails(authCheck(root), /must point to the checked-out commit/);
  git(root, 'checkout', 'main');
  fails(authCheck(root, { ACTOR: 'contributor' }), /Only the repository owner/);
  fails(authCheck(root, { CREATED: 'false' }), /cannot be moved/);
  git(root, 'tag', '-a', 'v0.1.0b2', '-m', 'Wrong version');
  fails(authCheck(root, { TAG: 'v0.1.0b2' }), /does not match VERSION/);
});

test('workflow packages only the committed addon and supplies release notes and the beta flag', (t) => {
  const root = fixture(t);
  const zip = 'StackChat-v0.1.0b1.zip';
  write(root, 'StackChat/local-only.lua', 'not committed');
  ok(run(root, 'bash', ['-c', workflowStep('Package installable addon ZIP')], { TAG: 'v0.1.0b1' }));
  const members = ok(run(root, 'unzip', ['-Z1', zip])).split('\n');
  assert.ok(members.includes('StackChat/StackChat.toc'));
  assert.ok(members.every((path) => path.startsWith('StackChat/')));
  assert.ok(!members.includes('StackChat/local-only.lua'));
  const publish = workflowStep('Publish GitHub release');
  const stub = 'gh() { printf "%s\\n" "$@"; }\n' + publish;
  const beta = ok(run(root, 'bash', ['-c', stub], { TAG: 'v0.1.0b1' }));
  const prod = ok(run(root, 'bash', ['-c', stub], { TAG: 'v0.1.0' }));
  assert.match(beta, /^release\ncreate\nv0\.1\.0b1\nStackChat-v0\.1\.0b1\.zip\n--verify-tag\n--notes-file\nCHANGELOG\.md/m);
  assert.match(beta, /--prerelease/);
  assert.doesNotMatch(prod, /--prerelease|--clobber/);
});
