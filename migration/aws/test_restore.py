import sqlite3
import tempfile
from pathlib import Path

from restore import migrate
from psycopg.errors import DuplicateSchema

with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp)/"fixture.sqlite"
    with sqlite3.connect(path) as con:
        for file in sorted(Path("drizzle").glob("*.sql")):
            con.executescript(file.read_text())
        con.execute("INSERT INTO conversations VALUES ('c','owner','테스트','model',1800000000000,1800000000001)")
        con.execute("INSERT INTO messages VALUES ('m','c','user','hello','model',1800000000002)")
    migrate(path)
    try:
        migrate(path)
    except DuplicateSchema:
        print("중복 적재 차단 확인")
    else:
        raise AssertionError("기존 검증 데이터 덮어쓰기")
