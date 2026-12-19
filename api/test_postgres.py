"""Optional second pass in disposable PostgreSQL schemas on a dedicated test DB."""
import os, uuid, unittest
from pathlib import Path
from unittest.mock import patch
from sqlalchemy import create_engine
import test_api
import app

@unittest.skipUnless(os.getenv("NOW_TEST_PG"), "Set NOW_TEST_PG to an isolated PostgreSQL URL")
class PostgresPilot(test_api.Pilot):
    def setUp(self):
        db_url=os.environ["NOW_TEST_PG"]
        schema="ng_"+uuid.uuid4().hex
        eng=create_engine(db_url,connect_args={"options":"-csearch_path="+schema})
        with eng.begin() as conn:
            conn.exec_driver_sql("CREATE SCHEMA "+schema)
            for sql in Path("schema.sql").read_text().split(";"):
                if sql.strip():
                    conn.exec_driver_sql(sql)
        def discard():
            with eng.begin() as conn:
                conn.exec_driver_sql("DROP SCHEMA "+schema+" CASCADE")
            eng.dispose()
        self.addCleanup(discard)
        with patch.object(app,"make_engine",return_value=eng):
            super().setUp()
