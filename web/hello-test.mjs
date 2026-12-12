// hello-test.mjs — evaluate a few forms in ECL compiled to WebAssembly (item 096).
// Usage: node hello-test.mjs path/to/hello.js
import { pathToFileURL } from 'node:url';

const factory = (await import(pathToFileURL(process.argv[2]).href)).default;
const started = performance.now();
const module = await factory();
const evaluate = module.cwrap('eval_string', 'string', ['string']);
const ready = performance.now();

const cases = [
  ['(+ 1 2)', '3'],
  ['(expt 2 100)', '1267650600228229401496703205376'],
  ['(format nil "~a" "blåbærsyltetøy")', '"blåbærsyltetøy"'],
  ['(handler-case (error "nei") (error (e) (princ-to-string e)))', '"nei"'],
  ['(car 1)', null],
];
let failed = 0;
for (const [form, expected] of cases) {
  const got = evaluate(form);
  const ok = expected === null ? got.startsWith('ERROR: ') : got === expected;
  if (!ok) failed++;
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${form} => ${got}`);
}
console.log(`most-positive-fixnum: ${evaluate('most-positive-fixnum')}`);
console.log(`start to first evaluation: ${(ready - started).toFixed(0)} ms`);
process.exit(failed ? 1 : 0);
