"""LeakGuard 대시보드 API (상담 창구).

팀별 클라우드 비용을 장부(leakguard DB)에서 계산해 보여 준다.
- DB 는 VIP(192.168.77.10)로 접속한다. db-1 이 멈추면 db-2 가 이어받는다.
- 일부러 앱 안에 캐시를 두지 않는다. 캐시는 정문(Nginx proxy_cache)에서만 한다 (6단계 비교용).
- /metrics 로 요청 수·상태 코드·응답 시간을 내보낸다 (에러율, p95 그래프의 재료).
"""
import os
import socket
import time
from decimal import Decimal

import pymysql
from flask import Flask, Response, g, jsonify, render_template_string, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

HOST = socket.gethostname()
DB = dict(
    host=os.environ.get("DB_HOST", "192.168.77.10"),
    user=os.environ["DB_USER"],
    password=os.environ["DB_PASSWORD"],
    database="leakguard",
    connect_timeout=2,
    read_timeout=5,
    cursorclass=pymysql.cursors.DictCursor,
)

app = Flask(__name__)
REQUESTS = Counter("lg_http_requests_total", "요청 수", ["path", "status"])
LATENCY = Histogram(
    "lg_http_request_duration_seconds", "응답 시간(초)", ["path"],
    buckets=(0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5),
)

TEAM_COST_SQL = """
SELECT team,
       COUNT(*)                                        AS resources,
       ROUND(SUM(hourly_cost) * 730)                   AS monthly_krw,
       SUM(owner IS NULL)                              AS orphan,
       ROUND(SUM(IF(owner IS NULL, hourly_cost, 0)) * 730) AS leak_krw
FROM resources
GROUP BY team
ORDER BY monthly_krw DESC
"""

SUMMARY_SQL = """
SELECT COUNT(*)                                        AS resources,
       ROUND(SUM(hourly_cost) * 730)                   AS monthly_krw,
       SUM(owner IS NULL)                              AS orphan,
       ROUND(SUM(IF(owner IS NULL, hourly_cost, 0)) * 730) AS leak_krw
FROM resources
"""


def query(sql):
    """장부에 한 번 물어보고 연결을 닫는다. 실패하면 예외가 올라가 503 으로 바뀐다."""
    conn = pymysql.connect(**DB)
    try:
        with conn.cursor() as cur:
            cur.execute(sql)
            rows = cur.fetchall()
    finally:
        conn.close()
    return [{k: (int(v) if isinstance(v, Decimal) else v) for k, v in r.items()} for r in rows]


@app.before_request
def _start_timer():
    g.t0 = time.perf_counter()


@app.after_request
def _record(resp):
    path = request.url_rule.rule if request.url_rule else "other"
    if path != "/metrics":
        REQUESTS.labels(path, str(resp.status_code)).inc()
        LATENCY.labels(path).observe(time.perf_counter() - g.t0)
    resp.headers["X-Served-By"] = HOST
    return resp


@app.errorhandler(pymysql.MySQLError)
def _db_error(e):
    return jsonify(error="db_unavailable", detail=str(e)[:120], served_by=HOST), 503


@app.get("/healthz")
def healthz():
    return "ok\n"


@app.get("/api/teams/cost")
def team_cost():
    return jsonify(served_by=HOST, teams=query(TEAM_COST_SQL))


@app.get("/api/summary")
def summary():
    return jsonify(served_by=HOST, **query(SUMMARY_SQL)[0])


PAGE = """<!doctype html>
<html lang="ko"><head><meta charset="utf-8"><title>LeakGuard</title>
<style>
 body{font-family:sans-serif;margin:2rem;color:#222}
 table{border-collapse:collapse}
 td,th{border:1px solid #ccc;padding:.3rem .6rem;text-align:right}
 th:first-child,td:first-child{text-align:left}
 .leak{color:#b00}
</style></head><body>
<h1>LeakGuard: 팀별 클라우드 비용</h1>
<p>전체 자원 {{ s.resources }}개 · 월 예상 {{ "{:,}".format(s.monthly_krw) }}원 ·
 <span class="leak">방치 자원 {{ s.orphan }}개, 월 {{ "{:,}".format(s.leak_krw) }}원 누수</span></p>
<table><tr><th>팀</th><th>자원</th><th>월 비용(원)</th><th>방치</th><th>누수(원)</th></tr>
{% for t in teams %}<tr><td>{{ t.team }}</td><td>{{ t.resources }}</td>
<td>{{ "{:,}".format(t.monthly_krw) }}</td><td>{{ t.orphan }}</td>
<td class="leak">{{ "{:,}".format(t.leak_krw) }}</td></tr>{% endfor %}
</table>
<p style="color:#888">응답한 창구: {{ host }} · 단가는 내부 가정값(config/pricing.yaml)</p>
</body></html>"""


@app.get("/")
def index():
    return render_template_string(
        PAGE, s=query(SUMMARY_SQL)[0], teams=query(TEAM_COST_SQL), host=HOST
    )


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)
