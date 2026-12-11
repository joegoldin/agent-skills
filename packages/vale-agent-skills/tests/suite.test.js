'use strict';
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { mkdtempSync, writeFileSync, rmSync } = require('node:fs');
const { join } = require('node:path');
const { tmpdir } = require('node:os');
const dir = mkdtempSync(join(tmpdir(), 'suite with spaces '));
function run(args, input = '', code = 0) {
  const r = spawnSync('lint-prose', args, { input, encoding: 'utf8' });
  assert.equal(r.status, code, `${r.stderr}\n${r.stdout}`);
  return r.stdout;
}
try {
  const file = join(dir, 'guide draft.md');
  const style = join(dir, 'house.json');
  writeFileSync(style, '{"mechanics":{"semicolons":"never"}}');
  writeFileSync(file, '# How to read a queue\n\nIn this tutorial, you will learn to inspect the queue; keep the old one.\n');
  const [guide] = JSON.parse(run(['--mode','how-to','--json','--style',style,file]));
  assert.deepEqual(guide.checks, ['detector','house','avoid-ai','diataxis-how-to','simple-english-procedural']);
  assert(guide.findings.some(f => f.rule === 'Diataxis.HowToTeaching'));
  assert(guide.findings.some(f => f.rule === 'House.semicolon-not-allowed' && f.line === 3));
  assert(!guide.findings.some(f => f.rule === 'SimpleEnglish.Semicolons'));
  run(['--check','--style',style,file], '', 1);
  const before = 'It is worth noting that we can ship faster without sacrificing quality.\n';
  const [review] = JSON.parse(run(['--json','-'], before));
  assert.deepEqual(review.checks, ['detector','avoid-ai']);
  assert.equal(review.findings.filter(f => /without sacrificing quality/i.test(f.message)).length, 1);
  const clean = 'I’d keep the queues separate. A large import could hold up a small edit. Let’s check the wait times in a week.\n';
  assert.deepEqual(JSON.parse(run(['--json','-'], clean))[0].findings, []);
  const protectedText = '```md\nDelve into the tapestry. https://example.org/?utm_source=chatgpt.com\n```\n\n> Great question!\n';
  assert.deepEqual(JSON.parse(run(['--json','-'], protectedText))[0].findings, []);
  const [web] = JSON.parse(run(['--portable','--style',style,'--json',file]));
  assert.deepEqual(web.checks, ['detector','house']);
  run(['--portable','--mode','reference',file], '', 2);
  run(['--mode','typo',file], '', 2);
  run(['--style',file,file], '', 2);
  run([join(dir, 'missing.md')], '', 2);
  const [a,b] = JSON.parse(run(['--json',file,'-'], clean));
  assert.deepEqual([a.file,b.file], [file,'-']);
  console.log('Combined reports, rule ownership, portable fallback, stdin and exit codes passed.');
} finally { rmSync(dir, {recursive:true,force:true}); }
