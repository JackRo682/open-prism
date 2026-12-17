"""읽기 전용 SQLite 스냅샷을 빈 PostgreSQL 검증 스키마에 한 번만 적재한다."""
import hashlib
import json
import os
from pathlib import Path
import sqlite3
import sys

import psycopg
from psycopg import sql

TABLES = ["conversations","messages","usage","files","rate_limits","wallet_events","payments","billing_config","account_flags","workspace_settings","public_shares","scheduled_tasks","media_assets","browser_sessions","work_artifacts"]

def checksum(rows):
    h = hashlib.sha256()
    for row in rows:
        h.update(json.dumps(row, ensure_ascii=False, separators=(",", ":")).encode())
        h.update(b"\n")
    return h.digest()

def migrate(path):
    with sqlite3.connect(path.resolve().as_uri()+"?mode=ro", uri=True) as src, psycopg.connect(os.environ["RESTORE_DSN"]) as db:
        src.execute("BEGIN")
        if db.info.dbname != "rehearsal":
            raise ValueError("검증 전용 DB만 허용")
        db.execute("CREATE SCHEMA prism_import")
        db.execute("SET LOCAL search_path TO prism_import")
        db.execute(Path(__file__).with_name("schema.sql").read_text())
        db.execute(Path(__file__).with_name("runtime.sql").read_text())
        names = {r[0] for r in src.execute("select name from sqlite_master where type='table'")}
        unknown = {n for n in names-set(TABLES) if not n.startswith(("sqlite_", "_cf_", "__drizzle")) and n != "d1_migrations"}
        if unknown or set(TABLES)-names or src.execute("PRAGMA foreign_key_check").fetchone():
            raise ValueError("원본 스키마 또는 외래키 불일치")
        total = 0
        for name in TABLES:
            cols = [x[1] for x in src.execute(f'PRAGMA table_info("{name}")')]
            target = [x[0] for x in db.execute("SELECT column_name FROM information_schema.columns WHERE table_schema='prism_import' AND table_name=%s ORDER BY ordinal_position",(name,))]
            if cols != target:
                raise ValueError(name+" 열 불일치")
            rows = src.execute(f'SELECT rowid,* FROM "{name}" ORDER BY rowid')
            with db.cursor().copy(sql.SQL('COPY {} FROM STDIN').format(sql.Identifier(name))) as copy:
                for row in rows:
                    copy.write_row(row[1:])
                    total += 1
            # 정렬 규칙 차이를 제거하기 위해 각 행의 해시를 정렬한다.
            left = sorted(checksum([r]) for r in src.execute(f'SELECT * FROM "{name}"'))
            with db.cursor(name="verify") as cursor:
                cursor.execute(sql.SQL("SELECT * FROM {}").format(sql.Identifier(name)))
                right = sorted(checksum([r]) for r in cursor)
            if left != right:
                raise ValueError(name+" 검증 실패")
    print(f"검증 완료: {len(TABLES)}개 테이블, {total}건")

if __name__ == "__main__":
    migrate(Path(sys.argv[1]))
