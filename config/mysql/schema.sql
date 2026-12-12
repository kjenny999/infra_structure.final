-- LeakGuard 장부 (보호 목록 DB). db-1 에서 실행하면 db-2 로 복제된다.
CREATE DATABASE IF NOT EXISTS leakguard CHARACTER SET utf8mb4;
USE leakguard;

-- 자원 장부: mock = 모의 데이터(대시보드·부하용, 정리 대상 아님), cloud = 실제 lg- 자원(worker 가 스캔)
CREATE TABLE IF NOT EXISTS resources (
  id          VARCHAR(64)   PRIMARY KEY,
  name        VARCHAR(128)  NOT NULL,
  kind        ENUM('vm','disk','ip') NOT NULL,
  source      ENUM('mock','cloud')   NOT NULL DEFAULT 'mock',
  team        VARCHAR(32),
  owner       VARCHAR(64),
  state       VARCHAR(32)   NOT NULL,
  attached    BOOLEAN       NOT NULL DEFAULT TRUE,
  size_gb     INT           NOT NULL DEFAULT 0,
  hourly_cost DECIMAL(10,2) NOT NULL DEFAULT 0,
  created_at  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  idle_since  DATETIME      NULL,
  last_seen   DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_team (team),
  INDEX idx_source_kind (source, kind)
);

-- 보호 목록: 지우면 안 되는 운영 자원. 사람(관리자)만 고친다.
CREATE TABLE IF NOT EXISTS protected (
  name      VARCHAR(128) PRIMARY KEY,
  reason    VARCHAR(255) NOT NULL,
  added_by  VARCHAR(64)  NOT NULL,
  added_at  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- 청소 일지: 후보 판정, 정지, 삭제, 건너뜀, 중단(fail-closed)
CREATE TABLE IF NOT EXISTS actions (
  id            BIGINT AUTO_INCREMENT PRIMARY KEY,
  at            DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  mode          ENUM('before','after') NOT NULL,
  resource_id   VARCHAR(64),
  resource_name VARCHAR(128),
  action        ENUM('candidate','stop','delete','skip','halt') NOT NULL,
  reason        VARCHAR(255),
  result        VARCHAR(32),
  INDEX idx_at (at)
);

-- 출입 기록
CREATE TABLE IF NOT EXISTS audit_log (
  id      BIGINT AUTO_INCREMENT PRIMARY KEY,
  at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  actor   VARCHAR(64)  NOT NULL,
  action  VARCHAR(64)  NOT NULL,
  target  VARCHAR(128),
  result  VARCHAR(32)  NOT NULL,
  detail  VARCHAR(255),
  INDEX idx_at (at)
);
