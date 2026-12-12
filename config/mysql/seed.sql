-- 모의 자원 4,000건 (기획서 규모 가정: 팀 40 x 자원 100, 방치 약 5%)
-- 단가는 config/pricing.yaml 과 같다: VM 70원/h, 정지 VM 은 디스크만 6원/h, 디스크 50GB 15원/h, IP 7원/h
-- 비율: VM 60%, 디스크 30%, IP 10%. seq % 60 이 0, 7, 9 인 것(약 5%)은 방치 자원(owner 없음)
USE leakguard;
DELETE FROM resources WHERE source = 'mock';

INSERT INTO resources (id, name, kind, source, team, owner, state, attached, size_gb, hourly_cost, created_at, idle_since)
SELECT
  CONCAT('mock-', LPAD(seq, 5, '0')),
  CONCAT('mock-', ELT(1 + seq % 10, 'vm','vm','vm','vm','vm','vm','disk','disk','disk','ip'), '-', LPAD(seq, 5, '0')),
  ELT(1 + seq % 10, 'vm','vm','vm','vm','vm','vm','disk','disk','disk','ip'),
  'mock',
  CONCAT('team-', LPAD(1 + seq % 40, 2, '0')),
  IF(seq % 60 IN (0, 7, 9), NULL, CONCAT('dev-', LPAD(1 + seq % 280, 3, '0'))),
  CASE WHEN seq % 10 < 6 THEN IF(seq % 60 = 0, 'Stopped', 'Running')
       WHEN seq % 10 < 9 THEN 'Ready'
       ELSE 'Allocated' END,
  NOT (seq % 60 IN (7, 9)),
  CASE WHEN seq % 10 < 6 THEN 20 WHEN seq % 10 < 9 THEN 50 ELSE 0 END,
  CASE WHEN seq % 10 < 6 THEN IF(seq % 60 = 0, 6.00, 70.00)
       WHEN seq % 10 < 9 THEN 15.00
       ELSE 7.00 END,
  NOW() - INTERVAL (seq % 365) DAY,
  IF(seq % 60 IN (0, 7, 9), NOW() - INTERVAL (1 + seq % 30) DAY, NULL)
FROM seq_1_to_4000;
