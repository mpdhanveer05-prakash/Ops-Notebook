// k6 load script for the C11 deployment labs: steady read traffic through the proxy.
// BASE, RATE (requests per second) and DURATION can be set with -e.
// The threshold makes k6 exit non-zero if ANY request failed.
import http from 'k6/http';
import { check } from 'k6';

export const options = {
  scenarios: {
    steady: {
      executor: 'constant-arrival-rate',
      rate: Number(__ENV.RATE || 20),
      timeUnit: '1s',
      duration: __ENV.DURATION || '60s',
      preAllocatedVUs: 20,
      maxVUs: 60,
    },
  },
  thresholds: { http_req_failed: ['rate==0'] },
};

export default function () {
  const res = http.get(`${__ENV.BASE || 'http://127.0.0.1:8080'}/orders`);
  check(res, { 'status is 200': (r) => r.status === 200 });
}
