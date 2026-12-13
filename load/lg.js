// LeakGuard 부하 시험 대본.
// PROFILE=smoke|baseline|step|steady, BASE_URL=http://<lb>, TESTID=결과 이름
import http from 'k6/http';
import { check, sleep } from 'k6';
import { Rate } from 'k6/metrics';

const BASE = __ENV.BASE_URL;
const PROFILE = __ENV.PROFILE || 'baseline';

const PROFILES = {
  smoke:    { executor: 'constant-vus', vus: 2,  duration: '20s' },
  baseline: { executor: 'constant-vus', vus: 10, duration: '3m' },
  step: { executor: 'ramping-vus', startVUs: 0, stages: [
    { duration: '1m', target: 20 },  { duration: '2m', target: 20 },
    { duration: '1m', target: 50 },  { duration: '2m', target: 50 },
    { duration: '1m', target: 100 }, { duration: '2m', target: 100 },
    { duration: '1m', target: 200 }, { duration: '2m', target: 200 },
    { duration: '30s', target: 0 },
  ] },
  // 한계 찾기: 초당 요청 수를 100 → 300 → 600 → 1000 으로 (손님이 쉬지 않음)
  stress: { executor: 'ramping-arrival-rate', startRate: 50, timeUnit: '1s', preAllocatedVUs: 100, maxVUs: 600, stages: [
    { duration: '1m', target: 100 },  { duration: '2m', target: 100 },
    { duration: '1m', target: 300 },  { duration: '2m', target: 300 },
    { duration: '1m', target: 600 },  { duration: '2m', target: 600 },
    { duration: '1m', target: 1000 }, { duration: '2m', target: 1000 },
  ] },
  // 7단계 배경 트래픽에도 쓴다
  steady: { executor: 'constant-vus', vus: Number(__ENV.VUS || 30), duration: __ENV.DURATION || '10m' },
};

export const options = {
  scenarios: { main: PROFILES[PROFILE] },
  thresholds: { http_req_duration: ['p(95)<500'], http_req_failed: ['rate<0.01'] },  // SLO
  summaryTrendStats: ['avg', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
};

const cacheHit = new Rate('lg_cache_hit');
const PATHS = [
  '/api/teams/cost', '/api/teams/cost', '/api/teams/cost', '/api/teams/cost', '/api/teams/cost', '/api/teams/cost',
  '/api/summary', '/api/summary', '/api/summary',
  '/',
];

export default function () {
  const path = PATHS[Math.floor(Math.random() * PATHS.length)];
  const res = http.get(`${BASE}${path}`, { tags: { name: path }, timeout: '10s' });
  check(res, { 'status 200': (r) => r.status === 200 });
  cacheHit.add(res.headers['X-Cache-Status'] === 'HIT');
  if (PROFILE !== 'stress') sleep(0.5 + Math.random());
}

export function handleSummary(data) {
  const m = data.metrics;
  const r = (x) => Math.round(x * 100) / 100;
  const out = {
    testid: __ENV.TESTID, profile: PROFILE,
    requests: m.http_reqs.values.count,
    rps: r(m.http_reqs.values.rate),
    p50_ms: r(m.http_req_duration.values.med),
    p95_ms: r(m.http_req_duration.values['p(95)']),
    p99_ms: r(m.http_req_duration.values['p(99)']),
    max_ms: r(m.http_req_duration.values.max),
    error_rate_pct: r(m.http_req_failed.values.rate * 100),
    cache_hit_pct: r(m.lg_cache_hit.values.rate * 100),
    slo_pass: !Object.values(m.http_req_duration.thresholds || {}).some((t) => !t.ok)
           && !Object.values(m.http_req_failed.thresholds || {}).some((t) => !t.ok),
  };
  return {
    stdout: JSON.stringify(out, null, 2) + '\n',
    [`results/${__ENV.TESTID}.json`]: JSON.stringify(out, null, 2),
  };
}
