// Markdown summary of one guild-soak output directory (report.json + samples.ndjson), for a CI job summary.
// Reporting only: the exit code is 0 whatever the soak's result, which the soak step itself already set.
import fs from 'node:fs';
import path from 'node:path';
const dir = process.argv[2];
if (!dir) throw Error('usage: node guild-soak-summary.mjs <soak-output-dir>');
const read = (f) => { try { return fs.readFileSync(path.join(dir, f), 'utf8'); } catch { return null; } };
const report = JSON.parse(read('report.json') || 'null');
const out = [];
if (!report) {
  const meta = JSON.parse(read('meta.json') || 'null');
  out.push('### Long soak: no report', '', meta ? `Started ${meta.started} on ${meta.revision}; the runner stopped it before it wrote report.json (job or step timeout).` : 'The soak did not start (no meta.json).');
  console.log(out.join('\n'));
  process.exit(0);
}
const rows = (read('samples.ndjson') || '').trim().split('\n').filter(Boolean).map((l) => JSON.parse(l));
const m = report.meta || {}, r = report.report || {}, f = r.frames || report.last?.frames || {};
const num = (v, d = 1) => (Number.isFinite(v) ? v.toFixed(d) : '–');
const mb = (v) => (Number.isFinite(v) ? (v / 1e6).toFixed(0) + ' MB' : '–');
const play = rows.filter((x) => Number.isFinite(x.wallS) && Number.isFinite(x.engineS));
const lastPlay = play.at(-1);
out.push(`### Long soak: ${report.status === 'passed' ? 'passed' : 'FAILED'}`, '');
if (report.failure) out.push('```', String(report.failure).split('\n').slice(0, 3).join('\n'), '```', '');
out.push('| | |', '|---|---|',
  `| revision | \`${m.revision}\` (${m.smoke ? 'smoke' : 'full'} profile) |`,
  `| browser / renderer | ${m.browser?.product || '–'} / ${m.device?.renderer || '–'} |`,
  `| viewport / canvas | ${(m.device?.viewport || []).join('×') || '–'} / ${(m.device?.canvas || []).join('×') || '–'} |`,
  `| watchdogs | wall scale ${m.options?.wallScale ?? 1}, frame stall ${m.options?.stallS ?? '–'} s, boot ${m.bootTimeoutS ?? '–'} s |`,
  `| elapsed | ${num(report.elapsedS / 60)} min wall, ${num(lastPlay?.engineS)} s engine (engine/wall ${lastPlay ? num(lastPlay.engineS / lastPlay.wallS, 3) : '–'}) |`,
  `| frames | ${f.n ?? '–'} browser frames, mean ${f.n ? num(f.sumMs / f.n, 0) : '–'} ms, longest ${f.maxMs ?? '–'} ms |`,
  `| samples | ${report.rows} rows, ${(r.visits || []).length} site visits, last phase \`${report.last?.phase ?? '–'}\` |`);
const last = rows.at(-1);
if (last) out.push(
  `| memory (last) | JS heap ${mb(last.cdp?.jsHeapBytes)}, GL estimate ${mb(last.gpu?.estimatedBytes)}, renderer ${last.renderer?.geometries ?? '–'} geometries / ${last.renderer?.textures ?? '–'} textures |`);
if (r.pool) out.push(`| humanoid pool | seen ${r.pool.seen}, reused ${r.pool.reused}, returned ${r.pool.returned}, idle-disposed ${r.pool.drained}, pooled at end ${r.pool.pooled} |`);
if (Array.isArray(f.histogram) && Array.isArray(f.boundsMs)) {
  const label = (i) => (i < f.boundsMs.length ? `≤${f.boundsMs[i]} ms` : `>${f.boundsMs.at(-1)} ms`);
  out.push('', 'Frame wall-time histogram: ' + f.histogram.map((n, i) => (n ? `${label(i)}: ${n}` : null)).filter(Boolean).join(' · '));
}
if (Array.isArray(f.slow) && f.slow.length) {
  const top = [...f.slow].sort((a, b) => b.ms - a.ms).slice(0, 5);
  out.push('', 'Longest frames: ' + top.map((s) => `${s.ms} ms (${s.phase}${s.site ? ' ' + s.site : ''})`).join(' · '));
}
console.log(out.join('\n'));
